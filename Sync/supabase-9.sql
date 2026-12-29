-- Uptempo sync, part 9: lets the coach's goals in. Run once in Supabase: SQL Editor -> New query ->
-- paste -> Run. Run the parts in order, once each: a part run again after a later one puts its older version back.
--
-- Part 8 taught submit_change about 'goals', but the proposals table still had its own list of
-- types from part 2 without it, so every goals change was refused. This is that list, with goals.

alter table public.proposals drop constraint if exists proposals_type_check;
alter table public.proposals add constraint proposals_type_check
  check (type in ('fuel_targets','fuel_log','body_metrics','training_setup','injury_add','goals'));
