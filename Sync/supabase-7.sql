-- Uptempo sync, part 7: lifts the app does not have. Run once in Supabase: SQL Editor -> New query ->
-- paste -> Run. Run the parts in order, once each: a part run again after a later one puts its older version back.
--
-- With "Help grow the exercise list" switched on (Settings > Backup & data; off by default), adding a
-- lift by typing a name the app does not know sends that name alone: no account, sets, weights or day.
-- One row per name and how often it was asked for. The app's key cannot read the table: the only way
-- in is the function below, which adds to a count.

create table if not exists public.lift_wanted (
  name text primary key check (char_length(name) between 3 and 50 and name ~ '^[a-z]+( [a-z]+){0,4}$'),
  asked integer not null default 1,
  first_at timestamptz not null default now(),
  last_at timestamptz not null default now()
);
alter table public.lift_wanted enable row level security;
-- No policies: the app's key cannot select, insert, update or delete rows directly.

create or replace function public.lift_want(p_name text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_name is null or char_length(p_name) not between 3 and 50 or p_name !~ '^[a-z]+( [a-z]+){0,4}$' then return; end if;
  -- Keep the table small: no new names once it holds 20,000.
  if not exists (select 1 from public.lift_wanted where name = p_name) and (select count(*) from public.lift_wanted) >= 20000 then return; end if;
  insert into public.lift_wanted (name) values (p_name)
  on conflict (name) do update set asked = public.lift_wanted.asked + 1, last_at = now();
end $$;
revoke all on function public.lift_want(text) from public;
grant execute on function public.lift_want(text) to anon, authenticated;

-- To see what is being asked for (in the SQL Editor, as the owner):
--   select name, asked, last_at from public.lift_wanted where asked >= 2 order by asked desc limit 100;
