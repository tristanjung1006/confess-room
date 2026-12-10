-- Per-IP throttling. The venue shares one Wi-Fi IP, so limits only stop scripted floods,
-- not a busy room.
create table public.rate_events (
  ip text not null,
  kind text not null,
  at timestamptz not null default now()
);
create index rate_events_lookup on public.rate_events (ip, kind, at desc);
alter table public.rate_events enable row level security; -- no policies: service role / definer only

create or replace function public.client_ip() returns text language sql stable as $$
  select coalesce(split_part(current_setting('request.headers', true)::json->>'x-forwarded-for', ',', 1), 'unknown')
$$;

create or replace function public.react(cid bigint, client uuid, k text)
returns void language plpgsql security definer set search_path = public as $$
declare ip text := client_ip();
begin
  if (select count(*) from rate_events where rate_events.ip = react.ip and kind = 'react' and at > now() - interval '1 minute') >= 400 then
    raise exception 'slow down';
  end if;
  insert into reactions values (cid, client, k) on conflict do nothing;
  if not found then return; end if;
  insert into rate_events (ip, kind) values (ip, 'react');
  update confessions set
    likes  = likes  + (k = 'relate')::int,
    laughs = laughs + (k = 'laugh')::int,
    fires  = fires  + (k = 'fire')::int,
    shocks = shocks + (k = 'shock')::int
  where id = cid;
end $$;

-- The old single-like path is no longer used by the page; close it so it can't be scripted.
revoke execute on function public.like_confession(bigint, uuid) from anon;
