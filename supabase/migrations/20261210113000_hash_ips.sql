-- Keep the "anonymous" promise: never store raw IPs. Throttle keys are salted hashes,
-- and throttle rows are dropped after an hour.
create table public.app_secret (k text primary key, v text not null);
alter table public.app_secret enable row level security; -- no policies
insert into public.app_secret values ('ip_salt', encode(gen_random_bytes(24), 'hex'));

create or replace function public.hash_ip(raw text) returns text
language sql stable security definer set search_path = public as $$
  select md5((select v from app_secret where k = 'ip_salt') || coalesce(raw, 'unknown'))
$$;
revoke execute on function public.hash_ip(text) from public, anon, authenticated;

create or replace function public.client_ip() returns text
language sql stable security definer set search_path = public as $$
  select hash_ip(split_part(current_setting('request.headers', true)::json->>'x-forwarded-for', ',', 1))
$$;

truncate public.rate_events;

create or replace function public.purge_rate_events() returns void
language sql security definer set search_path = public as $$
  delete from rate_events where at < now() - interval '1 hour'
$$;
revoke execute on function public.purge_rate_events() from public, anon, authenticated;
