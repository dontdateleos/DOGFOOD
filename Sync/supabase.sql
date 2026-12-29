-- Uptempo personal cloud sync. Run once in Supabase: SQL Editor -> New query -> paste -> Run.
-- Run the parts in order, once each: a part run again after a later one puts its older version back. Nothing here is readable by anyone but you, except through a key you create.

create extension if not exists pgcrypto with schema extensions;

-- The latest plan proposals. The app only reads these; plans arrive through submit_plan().
create table if not exists public.plans (
  user_id uuid not null references auth.users(id) on delete cascade,
  id uuid not null,
  revision int,
  updated_at timestamptz not null,
  received_at timestamptz not null default now(),
  plan jsonb not null,
  primary key (user_id, id)
);

-- One row per user: the summary export the app writes (sessions, readiness, sleep, hrv, weight, nutrition).
create table if not exists public.exports (
  user_id uuid primary key references auth.users(id) on delete cascade,
  exported_at timestamptz not null default now(),
  data jsonb not null
);

-- Keys for a coach (an assistant). Only a hash is stored. scope: 'write' = send plans and read the current plan;
-- 'read' = also read the export.
create table if not exists public.agent_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  scope text not null check (scope in ('write','read')),
  label text,
  token_hash text not null unique,
  created_at timestamptz not null default now(),
  last_used_at timestamptz,
  revoked boolean not null default false
);

alter table public.plans enable row level security;
alter table public.exports enable row level security;
alter table public.agent_tokens enable row level security;

drop policy if exists plans_select_own on public.plans;
create policy plans_select_own on public.plans for select to authenticated using (user_id = auth.uid());

drop policy if exists exports_select_own on public.exports;
create policy exports_select_own on public.exports for select to authenticated using (user_id = auth.uid());
drop policy if exists exports_insert_own on public.exports;
create policy exports_insert_own on public.exports for insert to authenticated with check (user_id = auth.uid());
drop policy if exists exports_update_own on public.exports;
create policy exports_update_own on public.exports for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists tokens_select_own on public.agent_tokens;
create policy tokens_select_own on public.agent_tokens for select to authenticated using (user_id = auth.uid());

-- You create a key from the app; the raw key is shown once and never stored.
create or replace function public.create_agent_token(p_scope text, p_label text default null)
returns text language plpgsql security definer set search_path = public, extensions as $$
declare raw text;
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  if p_scope not in ('write','read') then raise exception 'scope must be write or read'; end if;
  raw := 'dfk_' || encode(extensions.gen_random_bytes(24), 'hex');
  insert into public.agent_tokens(user_id, scope, label, token_hash)
  values (auth.uid(), p_scope, p_label, encode(extensions.digest(raw, 'sha256'), 'hex'));
  return raw;
end $$;

create or replace function public.revoke_agent_token(p_id uuid)
returns void language sql security definer set search_path = public as $$
  update public.agent_tokens set revoked = true where id = p_id and user_id = auth.uid();
$$;

create or replace function public._agent_user(p_token text, p_need_read boolean)
returns uuid language plpgsql security definer set search_path = public, extensions as $$
declare r public.agent_tokens;
begin
  select * into r from public.agent_tokens
   where token_hash = encode(extensions.digest(coalesce(p_token,''), 'sha256'), 'hex') and not revoked;
  if not found then raise exception 'invalid key'; end if;
  if p_need_read and r.scope <> 'read' then raise exception 'this key cannot read exports'; end if;
  update public.agent_tokens set last_used_at = now() where id = r.id;
  return r.user_id;
end $$;

-- A coach sends a plan. It is always stored as a proposal; the app asks you before applying it.
create or replace function public.submit_plan(p_token text, p_plan jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; pid uuid; upd timestamptz;
begin
  uid := public._agent_user(p_token, false);
  if (p_plan->>'schema_version') is distinct from '1' then raise exception 'schema_version must be 1'; end if;
  if jsonb_typeof(p_plan->'block'->'weeks') is distinct from 'array' then raise exception 'block.weeks is required'; end if;
  pid := (p_plan->>'id')::uuid;
  upd := (p_plan->>'updated_at')::timestamptz;
  p_plan := jsonb_set(p_plan, '{status}', '"proposed"') - '_example';
  insert into public.plans(user_id, id, revision, updated_at, plan)
  values (uid, pid, nullif(p_plan->>'revision','')::int, upd, p_plan)
  on conflict (user_id, id) do update
    set revision = excluded.revision, updated_at = excluded.updated_at, plan = excluded.plan, received_at = now();
  return jsonb_build_object('ok', true, 'id', pid, 'updated_at', upd);
end $$;

-- The coach reads the plan currently on file (so it can revise it).
create or replace function public.read_plan(p_token text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; j jsonb;
begin
  uid := public._agent_user(p_token, false);
  select plan into j from public.plans where user_id = uid order by received_at desc limit 1;
  return j;
end $$;

-- A coach with a read key reads the summary export.
create or replace function public.read_export(p_token text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; j jsonb;
begin
  uid := public._agent_user(p_token, true);
  select data into j from public.exports where user_id = uid;
  return j;
end $$;

revoke all on function public._agent_user(text, boolean) from public, anon, authenticated;
grant execute on function public.submit_plan(text, jsonb) to anon, authenticated;
grant execute on function public.read_plan(text) to anon, authenticated;
grant execute on function public.read_export(text) to anon, authenticated;
grant execute on function public.create_agent_token(text, text) to authenticated;
grant execute on function public.revoke_agent_token(uuid) to authenticated;
