-- Uptempo sync, part 6: foods the app's list lacks. Run once in Supabase: SQL Editor -> New query ->
-- paste -> Run. Run the parts in order, once each: a part run again after a later one puts its older version back.
--
-- With "Help grow the food list" switched on (Settings > Backup & data; off by default), a meal typed
-- in by hand whose name is not in the app's food list sends that name alone: no account, no amounts,
-- no day. This keeps one row per name and how often it was asked for, so the common ones can be
-- found, checked and added to the list. Nobody can read the table through the app's key: the only
-- way in is the function below, which adds to a count.

create table if not exists public.food_wanted (
  name text primary key check (char_length(name) between 3 and 40 and name ~ '^[a-z]+( [a-z]+){0,3}$'),
  asked integer not null default 1,
  first_at timestamptz not null default now(),
  last_at timestamptz not null default now()
);
alter table public.food_wanted enable row level security;
-- No policies: the app's key cannot select, insert, update or delete rows directly.

create or replace function public.food_want(p_name text) returns void
language plpgsql security definer set search_path = public as $$
begin
  -- The app already tidies the name; anything else is dropped without a word.
  if p_name is null or char_length(p_name) not between 3 and 40 or p_name !~ '^[a-z]+( [a-z]+){0,3}$' then return; end if;
  -- Keep the table small: no new names once it holds 20,000.
  if not exists (select 1 from public.food_wanted where name = p_name) and (select count(*) from public.food_wanted) >= 20000 then return; end if;
  insert into public.food_wanted (name) values (p_name)
  on conflict (name) do update set asked = public.food_wanted.asked + 1, last_at = now();
end $$;
revoke all on function public.food_want(text) from public;
grant execute on function public.food_want(text) to anon, authenticated;

-- To see what is being asked for (in the SQL Editor, as the owner):
--   select name, asked, last_at from public.food_wanted where asked >= 2 order by asked desc limit 100;
