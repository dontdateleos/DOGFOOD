-- Uptempo sync, part 5: tighter locks. Run once in Supabase: SQL Editor -> New query -> paste -> Run.
-- Run the parts in order, once each: a part run again after a later one puts its older version back. Needs parts 1 to 4 run first. The apps already on phones keep working.
--
-- What it does:
--   A. Signed-out visitors lose every table right; signed-in ones keep only what the app uses.
--   B. Coach keys: five live ones at most, a short label, and revoking one deletes it. When the last
--      key that can read the summary goes, the summary goes with it.
--   C. What a coach key may send: a plan of 512 KB at most (the five newest kept), a change of 16 KB
--      at most (twenty waiting at most; answered ones leave after 90 days, unanswered after 30).
--   D. Backup rows: 2 MB a record, 20,000 records an account, and no edit time from the future.
--   E. The coach summary: 4 MB at most, and only stored while a key that can read it exists.
--   F. Every function runs with an empty search path and only the roles that need it may call it.

-- A. Least privilege. Row level security stays the main guard.
revoke all on public.plans, public.exports, public.agent_tokens, public.proposals, public.user_data from anon;
revoke all on public.agent_tokens, public.plans, public.proposals from authenticated;
grant select (id, user_id, scope, label, created_at, last_used_at, revoked) on public.agent_tokens to authenticated;
grant select on public.plans, public.proposals to authenticated;
grant update (status, decided_at) on public.proposals to authenticated;

-- B. Keys.
create or replace function public.create_agent_token(p_scope text, p_label text default null)
returns text language plpgsql security definer set search_path = '' as $$
declare raw text; uid uuid := auth.uid();
begin
  if uid is null then raise exception 'sign in first'; end if;
  if p_scope is null or p_scope not in ('write','read') then raise exception 'scope must be write or read'; end if;
  if (select count(*) from public.agent_tokens where user_id = uid and not revoked) >= 5 then
    raise exception 'too many keys: revoke one first';
  end if;
  raw := 'dfk_' || encode(extensions.gen_random_bytes(24), 'hex');
  insert into public.agent_tokens(user_id, scope, label, token_hash)
  values (uid, p_scope, left(p_label, 80), encode(extensions.digest(raw, 'sha256'), 'hex'));
  return raw;
end $$;

drop function if exists public.revoke_agent_token(uuid);
create function public.revoke_agent_token(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'sign in first'; end if;
  delete from public.agent_tokens where id = p_id and user_id = uid;
  if not exists (select 1 from public.agent_tokens where user_id = uid and scope = 'read' and not revoked) then
    delete from public.exports where user_id = uid;
  end if;
end $$;
delete from public.agent_tokens where revoked;
delete from public.exports e where not exists
  (select 1 from public.agent_tokens t where t.user_id = e.user_id and t.scope = 'read' and not t.revoked);

create or replace function public._agent_user(p_token text, p_need_read boolean)
returns uuid language plpgsql security definer set search_path = '' as $$
declare r public.agent_tokens;
begin
  if p_token is null or length(p_token) <> 52 or left(p_token, 4) <> 'dfk_' then raise exception 'invalid key'; end if;
  select * into r from public.agent_tokens
   where token_hash = encode(extensions.digest(p_token, 'sha256'), 'hex') and not revoked;
  if not found then raise exception 'invalid key'; end if;
  if p_need_read and r.scope <> 'read' then raise exception 'this key cannot read exports'; end if;
  if r.last_used_at is null or r.last_used_at < now() - interval '1 minute' then
    update public.agent_tokens set last_used_at = now() where id = r.id;
  end if;
  return r.user_id;
end $$;

-- C. What a coach key may send.
create or replace function public.submit_plan(p_token text, p_plan jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid; pid uuid; upd timestamptz;
begin
  uid := public._agent_user(p_token, false);
  if p_plan is null or jsonb_typeof(p_plan) <> 'object' then raise exception 'plan must be an object'; end if;
  if octet_length(p_plan::text) > 524288 then raise exception 'plan is too large (512 KB at most)'; end if;
  if (p_plan->>'schema_version') is distinct from '1' then raise exception 'schema_version must be 1'; end if;
  if jsonb_typeof(p_plan->'block'->'weeks') is distinct from 'array' then raise exception 'block.weeks is required'; end if;
  pid := (p_plan->>'id')::uuid;
  upd := (p_plan->>'updated_at')::timestamptz;
  if pid is null or upd is null then raise exception 'id and updated_at are required'; end if;
  p_plan := jsonb_set(p_plan, '{status}', '"proposed"') - '_example';
  insert into public.plans(user_id, id, revision, updated_at, plan)
  values (uid, pid, nullif(p_plan->>'revision','')::int, upd, p_plan)
  on conflict (user_id, id) do update
    set revision = excluded.revision, updated_at = excluded.updated_at, plan = excluded.plan, received_at = now();
  delete from public.plans p where p.user_id = uid and p.id not in
    (select q.id from public.plans q where q.user_id = uid order by q.received_at desc limit 5);
  return jsonb_build_object('ok', true, 'id', pid, 'updated_at', upd);
end $$;

create or replace function public.submit_change(p_token text, p_type text, p_payload jsonb, p_note text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid; pid uuid;
begin
  uid := public._agent_user(p_token, false);
  if p_type is null or p_type not in ('fuel_targets','fuel_log','body_metrics','training_setup','injury_add') then
    raise exception 'unknown change type';
  end if;
  if jsonb_typeof(p_payload) is distinct from 'object' then raise exception 'payload must be an object'; end if;
  if octet_length(p_payload::text) > 16384 then raise exception 'payload is too large (16 KB at most)'; end if;
  delete from public.proposals where user_id = uid and
    ((status <> 'pending' and created_at < now() - interval '90 days') or
     (status = 'pending' and created_at < now() - interval '30 days'));
  if (select count(*) from public.proposals where user_id = uid and status = 'pending') >= 20 then
    raise exception 'too many changes are waiting to be answered';
  end if;
  insert into public.proposals(user_id, type, note, payload) values (uid, p_type, left(p_note, 500), p_payload) returning id into pid;
  return jsonb_build_object('ok', true, 'id', pid, 'status', 'pending');
end $$;

-- D. Backup rows.
create or replace function public.user_data_keep_newest() returns trigger language plpgsql set search_path = '' as $$
begin
  if length(new.k) > 200 then raise exception 'key too long'; end if;
  if octet_length(new.v) > 2097152 then raise exception 'value too large'; end if;
  if new.updated_at > now() + interval '1 day' then new.updated_at := now(); end if;
  if tg_op = 'UPDATE' and new.updated_at < old.updated_at then return old; end if;
  if tg_op = 'INSERT' and not exists (select 1 from public.user_data where user_id = new.user_id and k = new.k)
     and (select count(*) from public.user_data where user_id = new.user_id) >= 20000 then
    raise exception 'backup is full';
  end if;
  new.synced_at := clock_timestamp();
  return new;
end $$;

-- E. The coach summary.
alter table public.exports drop constraint if exists exports_size;
alter table public.exports add constraint exports_size check (octet_length(data::text) <= 4194304) not valid;
drop policy if exists exports_insert_own on public.exports;
create policy exports_insert_own on public.exports for insert to authenticated with check (user_id = auth.uid()
  and exists (select 1 from public.agent_tokens t where t.user_id = auth.uid() and t.scope = 'read' and not t.revoked));
drop policy if exists exports_update_own on public.exports;
create policy exports_update_own on public.exports for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid()
  and exists (select 1 from public.agent_tokens t where t.user_id = auth.uid() and t.scope = 'read' and not t.revoked));

-- F. Functions.
alter function public.read_plan(text) set search_path = '';
alter function public.read_export(text) set search_path = '';
alter function public.read_proposals(text) set search_path = '';
alter function public.delete_my_account() set search_path = '';
revoke all on function public._agent_user(text, boolean) from public, anon, authenticated;
revoke execute on function public.create_agent_token(text, text), public.revoke_agent_token(uuid), public.delete_my_account() from public, anon;
grant execute on function public.create_agent_token(text, text), public.revoke_agent_token(uuid), public.delete_my_account() to authenticated;
grant execute on function public.submit_plan(text, jsonb), public.read_plan(text), public.read_export(text),
  public.submit_change(text, text, jsonb, text), public.read_proposals(text) to anon, authenticated;
