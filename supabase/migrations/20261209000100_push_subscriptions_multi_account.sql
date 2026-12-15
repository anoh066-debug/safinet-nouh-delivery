-- Allow one browser push endpoint to belong to multiple authenticated accounts.
-- Keep each account's subscription distinct so role-specific notifications can be routed.
begin;
alter table public.push_subscriptions drop constraint if exists push_subscriptions_endpoint_key;
create unique index if not exists push_subscriptions_endpoint_user_id_key
  on public.push_subscriptions (endpoint, user_id);
commit;
