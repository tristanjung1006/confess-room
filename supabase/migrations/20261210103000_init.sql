-- Confessions are written only through the `confess` edge function (service role),
-- so the anon key can read but never insert directly. That keeps moderation unskippable.
create table public.confessions (
  id bigint generated always as identity primary key,
  body text not null check (char_length(body) between 2 and 140),
  likes int not null default 0,
  created_at timestamptz not null default now()
);

create table public.likes (
  confession_id bigint references public.confessions(id) on delete cascade,
  client_id uuid not null,
  primary key (confession_id, client_id)
);

alter table public.confessions enable row level security;
alter table public.likes enable row level security;
create policy "read confessions" on public.confessions for select using (true);

-- One like per browser per confession; the PK on likes makes double-taps a no-op.
create or replace function public.like_confession(cid bigint, client uuid)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  insert into likes values (cid, client) on conflict do nothing;
  if found then
    update confessions set likes = likes + 1 where id = cid returning likes into n;
  else
    select likes into n from confessions where id = cid;
  end if;
  return n;
end $$;
grant execute on function public.like_confession(bigint, uuid) to anon;

alter publication supabase_realtime add table public.confessions;
