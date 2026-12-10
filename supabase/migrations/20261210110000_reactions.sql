-- Four reaction kinds instead of a single "relate"; likes stays as the relate count
-- so existing rows and the ranking keep working.
alter table public.confessions
  add column laughs int not null default 0,
  add column fires int not null default 0,
  add column shocks int not null default 0;

create table public.reactions (
  confession_id bigint references public.confessions(id) on delete cascade,
  client_id uuid not null,
  kind text not null check (kind in ('relate','laugh','fire','shock')),
  primary key (confession_id, client_id, kind)
);
alter table public.reactions enable row level security;

-- One reaction of each kind per browser per confession.
create or replace function public.react(cid bigint, client uuid, k text)
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into reactions values (cid, client, k) on conflict do nothing;
  if not found then return; end if;
  update confessions set
    likes  = likes  + (k = 'relate')::int,
    laughs = laughs + (k = 'laugh')::int,
    fires  = fires  + (k = 'fire')::int,
    shocks = shocks + (k = 'shock')::int
  where id = cid;
end $$;
grant execute on function public.react(bigint, uuid, text) to anon;
