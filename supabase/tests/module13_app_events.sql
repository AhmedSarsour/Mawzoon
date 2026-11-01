-- Module 13 Q5: a hostile guest can't read, forge or flood app_events. Always rolls back.
begin;

-- Fails unless p_sql raises exactly p_message (so a bug elsewhere can't pass as a refusal).
create function pg_temp.expect_error(p_sql text, p_message text) returns void
language plpgsql as $$
begin
  execute p_sql;
  raise exception 'FAIL: expected "%" from: %', p_message, p_sql;
exception when others then
  if sqlerrm like 'FAIL:%' then raise; end if;
  if sqlerrm not like p_message then
    raise exception 'FAIL: expected "%", got "%" from: %', p_message, sqlerrm, p_sql;
  end if;
end $$;
grant execute on function pg_temp.expect_error(text, text) to anon, authenticated;

insert into auth.users (id, is_anonymous) values
  ('00000000-0000-4000-8000-0000000000a1', true),
  ('00000000-0000-4000-8000-0000000000b2', true);
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000000a1","role":"authenticated"}', true);
set local role authenticated;

insert into public.app_events (event, props) values ('app_open', '{"plate":"x"}');

-- Forged owner or time: no column privilege.
select pg_temp.expect_error($$insert into public.app_events (anon_id, event)
  values ('00000000-0000-4000-8000-0000000000b2', 'app_open')$$, 'permission denied%');
select pg_temp.expect_error($$insert into public.app_events (event, at)
  values ('app_open', '2000-01-01')$$, 'permission denied%');
-- Reads, edits, deletes: nothing.
select pg_temp.expect_error($$select * from public.app_events$$, 'permission denied%');
select pg_temp.expect_error($$update public.app_events set event = 'app_open'$$, 'permission denied%');
select pg_temp.expect_error($$delete from public.app_events$$, 'permission denied%');
-- Garbage: unknown event, oversized or non-object props.
select pg_temp.expect_error($$insert into public.app_events (event) values ('free_text')$$, '%check constraint%');
select pg_temp.expect_error($$insert into public.app_events (event, props)
  values ('app_open', jsonb_build_object('x', (select string_agg(md5(i::text), '') from generate_series(1, 40) i)))$$, '%check constraint%');
select pg_temp.expect_error($$insert into public.app_events (event, props) values ('app_open', '[1]')$$, '%check constraint%');

-- Signed-out callers have no grant at all.
reset role;
set local role anon;
select pg_temp.expect_error($$insert into public.app_events (event) values ('app_open')$$, 'permission denied%');
reset role;

-- Who and when were set by the server.
do $$ begin
  if (select count(*) from public.app_events
       where anon_id = '00000000-0000-4000-8000-0000000000a1' and at = now()) <> 1 then
    raise exception 'FAIL: owner/time not set by the server';
  end if;
end $$;

-- The flood cap: 299 more fit, the next is refused; another guest is unaffected.
set local role authenticated;
insert into public.app_events (event) select 'plate_viewed' from generate_series(1, 299);
select pg_temp.expect_error($$insert into public.app_events (event) values ('plate_viewed')$$, 'rate_limited');
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000000b2","role":"authenticated"}', true);
insert into public.app_events (event) values ('plate_viewed');
reset role;

select 'module13_app_events: PASS';
rollback;
