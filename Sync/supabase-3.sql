-- Uptempo cloud backup. Run once in Supabase: SQL Editor -> New query -> paste -> Run. Run the parts in order, once each: a part run again after a later one puts its older version back.
-- One row per saved key. Rows are readable and writable only by the signed-in owner.

create table if not exists public.user_data (
  user_id uuid not null references auth.users(id) on delete cascade,
  k text not null,
  v text,
  deleted boolean not null default false,
  updated_at timestamptz not null default now(),   -- when the edit happened on the phone
  synced_at timestamptz not null default now(),    -- when the server received it (what other devices pull by)
  primary key (user_id, k)
);
alter table public.user_data add column if not exists synced_at timestamptz not null default now();
create index if not exists user_data_user_synced on public.user_data (user_id, synced_at);

alter table public.user_data enable row level security;
drop policy if exists ud_select_own on public.user_data;
create policy ud_select_own on public.user_data for select to authenticated using (user_id = auth.uid());
drop policy if exists ud_insert_own on public.user_data;
create policy ud_insert_own on public.user_data for insert to authenticated with check (user_id = auth.uid());
drop policy if exists ud_update_own on public.user_data;
create policy ud_update_own on public.user_data for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists ud_delete_own on public.user_data;
create policy ud_delete_own on public.user_data for delete to authenticated using (user_id = auth.uid());

-- The device sends its own edit time; keep the server's copy if it is newer (guards against a late, stale push).
create or replace function public.user_data_keep_newest() returns trigger language plpgsql as $$
begin
  if tg_op = 'UPDATE' and new.updated_at < old.updated_at then return old; end if;
  new.synced_at := clock_timestamp();
  return new;
end $$;
drop trigger if exists user_data_keep_newest on public.user_data;
create trigger user_data_keep_newest before insert or update on public.user_data for each row execute function public.user_data_keep_newest();

-- Delete my account and everything in it (App Store rule 5.1.1(v)). Cascades to every table above.
create or replace function public.delete_my_account() returns void
language plpgsql security definer set search_path = public, auth as $$
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  delete from auth.users where id = auth.uid();
end $$;
revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
