-- Uptempo: remove personal sync (cut 2026-12-19, CUTS.md). Run once in the Supabase SQL editor.
-- It drops the old coach tables and the token functions that anyone with the public key could call
-- (submit_plan, read_plan, read_export, submit_change, read_proposals). Account backup (user_data),
-- its trigger and delete_my_account stay as they are.
begin;
drop function if exists public.submit_plan(text, jsonb);
drop function if exists public.read_plan(text);
drop function if exists public.read_export(text);
drop function if exists public.submit_change(text, text, jsonb, text);
drop function if exists public.read_proposals(text);
drop function if exists public.create_agent_token(text, text);
drop function if exists public.revoke_agent_token(uuid);
drop function if exists public._agent_user(text, boolean);
drop table if exists public.proposals;
drop table if exists public.agent_tokens;
drop table if exists public.exports;
drop table if exists public.plans;
commit;

-- Check: only user_data should be left in public, with row level security on.
select tablename, rowsecurity from pg_tables where schemaname = 'public';
