-- Uptempo sync, part 11: lets the coach ask the app to build the plan. Run once in Supabase: SQL Editor ->
-- New query -> paste -> Run. Run the parts in order, once each: a part run again after a later one puts its older version back.
--
-- submit_change takes one more type, 'generate': the app's own planner builds the weeks from the goals
-- and setup in the app. It is still a proposal that waits in the app for Accept, with the same key
-- check, size limit and limit on how many may wait. The table's own list of types gets it too.

alter table public.proposals drop constraint if exists proposals_type_check;
alter table public.proposals add constraint proposals_type_check
  check (type in ('fuel_targets','fuel_log','body_metrics','training_setup','injury_add','goals','workout','generate'));

create or replace function public.submit_change(p_token text, p_type text, p_payload jsonb, p_note text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid; pid uuid;
begin
  uid := public._agent_user(p_token, false);
  if p_type is null or p_type not in ('fuel_targets','fuel_log','body_metrics','training_setup','injury_add','goals','workout','generate') then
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
