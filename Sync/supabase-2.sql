-- Uptempo sync, part 2: change proposals (nutrition, body metrics, training setup, injuries).
-- Run once in the Supabase SQL Editor (New query, paste, Run). Run the parts in order, once each: a part run again after a later one puts its older version back.

create table if not exists public.proposals (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  type text not null check (type in ('fuel_targets','fuel_log','body_metrics','training_setup','injury_add')),
  note text,
  payload jsonb not null,
  status text not null default 'pending' check (status in ('pending','accepted','rejected')),
  created_at timestamptz not null default now(),
  decided_at timestamptz
);

alter table public.proposals enable row level security;

drop policy if exists proposals_select_own on public.proposals;
create policy proposals_select_own on public.proposals for select to authenticated using (user_id = auth.uid());
drop policy if exists proposals_update_own on public.proposals;
create policy proposals_update_own on public.proposals for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- A coach proposes a change. It stays pending until you accept or reject it in the app.
create or replace function public.submit_change(p_token text, p_type text, p_payload jsonb, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; pid uuid;
begin
  uid := public._agent_user(p_token, false);
  if p_type not in ('fuel_targets','fuel_log','body_metrics','training_setup','injury_add') then
    raise exception 'unknown change type %', p_type;
  end if;
  if jsonb_typeof(p_payload) is distinct from 'object' then raise exception 'payload must be an object'; end if;
  insert into public.proposals(user_id, type, note, payload) values (uid, p_type, p_note, p_payload) returning id into pid;
  return jsonb_build_object('ok', true, 'id', pid, 'status', 'pending');
end $$;

-- The coach can see what happened to its proposals.
create or replace function public.read_proposals(p_token text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; j jsonb;
begin
  uid := public._agent_user(p_token, false);
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'type', type, 'note', note, 'status', status, 'created_at', created_at, 'decided_at', decided_at) order by created_at desc), '[]'::jsonb)
    into j from (select * from public.proposals where user_id = uid order by created_at desc limit 30) s;
  return j;
end $$;

grant execute on function public.submit_change(text, text, jsonb, text) to anon, authenticated;
grant execute on function public.read_proposals(text) to anon, authenticated;
