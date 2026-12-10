create or replace function public.react(cid bigint, client uuid, k text)
returns void language plpgsql security definer set search_path = public as $$
declare v_ip text := client_ip();
begin
  if (select count(*) from rate_events r where r.ip = v_ip and r.kind = 'react' and r.at > now() - interval '1 minute') >= 400 then
    raise exception 'slow down';
  end if;
  insert into reactions values (cid, client, k) on conflict do nothing;
  if not found then return; end if;
  insert into rate_events (ip, kind) values (v_ip, 'react');
  update confessions set
    likes  = likes  + (k = 'relate')::int,
    laughs = laughs + (k = 'laugh')::int,
    fires  = fires  + (k = 'fire')::int,
    shocks = shocks + (k = 'shock')::int
  where id = cid;
end $$;
revoke execute on function public.like_confession(bigint, uuid) from public;
