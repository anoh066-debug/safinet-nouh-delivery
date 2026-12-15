-- Keep a browser push endpoint distinct for each authenticated account and role.
-- This matches the client upsert conflict target: (endpoint, user_id, role).
begin;
alter table public.push_subscriptions drop constraint if exists push_subscriptions_endpoint_key;
drop index if exists public.push_subscriptions_endpoint_user_id_key;
create unique index if not exists push_subscriptions_endpoint_user_id_role_key
  on public.push_subscriptions (endpoint, user_id, role);
commit;
