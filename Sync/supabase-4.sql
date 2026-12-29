-- Uptempo sync, part 4: the app can delete its own coach summary. Run once in Supabase: SQL Editor ->
-- New query -> paste -> Run. Run the parts in order, once each: a part run again after a later one puts its older version back. Needs supabase.sql (the exports table) run first.
--
-- When the last key that can read the summary is revoked, the app deletes this account's one
-- exports row (Settings > Coach > Revoke). Before this policy the delete was refused, so the
-- summary stayed on the server until the account was deleted.

drop policy if exists exports_delete_own on public.exports;
create policy exports_delete_own on public.exports for delete to authenticated using (user_id = auth.uid());
