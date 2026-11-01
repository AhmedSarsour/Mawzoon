-- Module 13 Q5: anonymous funnel events. Clients may only add their own rows and
-- only choose event + props; who and when are set here, so neither can be forged.
-- No client can read this table. Cap and retention stop it being a free dumping ground.
create table if not exists public.app_events (
  id bigint generated always as identity primary key,
  anon_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  event text not null check (event in ('app_open', 'plate_viewed', 'plate_switched',
                                       'customize_opened', 'order_tapped', 'order_placed')),
  props jsonb not null default '{}'::jsonb
    check (jsonb_typeof(props) = 'object' and pg_column_size(props) <= 512),
  at timestamptz not null default now()
);
create index if not exists app_events_anon_at_idx on public.app_events (anon_id, at desc);
create index if not exists app_events_at_idx on public.app_events (at);

alter table public.app_events enable row level security;
revoke all on public.app_events from public, anon, authenticated;
grant insert (event, props) on public.app_events to authenticated;
drop policy if exists "app_events: add own" on public.app_events;
create policy "app_events: add own" on public.app_events for insert to authenticated
  with check (anon_id = (select auth.uid()));

-- At most 300 events per guest per hour. Definer: the guest can't read the table.
create or replace function private.cap_app_events()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if (select count(*) from public.app_events
       where anon_id = new.anon_id and at > now() - interval '1 hour') >= 300 then
    raise exception using errcode = 'P0001', message = 'rate_limited';
  end if;
  return new;
end $$;
drop trigger if exists app_events_cap on public.app_events;
create trigger app_events_cap before insert on public.app_events
  for each row execute function private.cap_app_events();

select cron.schedule('mawzoon-trim-events', '17 3 * * *',
  $$delete from public.app_events where at < now() - interval '90 days'$$);
