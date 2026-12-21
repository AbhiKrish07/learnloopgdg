-- Row Level Security isolation test. Run it in the Supabase SQL editor (or any SQL runner) against the project.
-- It creates two throwaway users, acts as each one under the same database role the app uses, and checks that neither
-- can read, change or delete the other's rows. It ends by raising an exception ON PURPOSE so everything rolls back:
-- nothing is left in the database. Success looks like: ERROR: ISOLATION OK (all N checks passed, rolled back).
-- Any failed check raises an error that starts with "ISOLATION FAILED".
do $$
declare
  a uuid := gen_random_uuid();
  b uuid := gen_random_uuid();
  share_id uuid;
  n int;
  checks int := 0;
  got jsonb;

begin
  insert into auth.users(id, aud, role, email) values
    (a, 'authenticated', 'authenticated', 'iso-a-' || a || '@example.invalid'),
    (b, 'authenticated', 'authenticated', 'iso-b-' || b || '@example.invalid');

  ---------------------------------------------------------------- user A writes
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', a::text, true);
  set local role authenticated;

  insert into public.user_data(user_id, data) values (a, '{"secret":"A"}');
  insert into public.shared_notebooks(title, data) values ('A shared', '{"x":1}') returning id into share_id;
  select count(*) into n from public.user_data where user_id = a;
  if n <> 1 then raise exception 'ISOLATION FAILED: A cannot read own user_data'; end if;
  checks := checks + 1;

  ---------------------------------------------------------------- user B tries to reach A's data
  reset role;
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', b::text, true);
  set local role authenticated;

  select count(*) into n from public.user_data;
  if n <> 0 then raise exception 'ISOLATION FAILED: B can see % user_data row(s)', n; end if;
  checks := checks + 1;

  update public.user_data set data = '{"secret":"hacked"}' where user_id = a;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'ISOLATION FAILED: B updated A user_data'; end if;
  checks := checks + 1;

  delete from public.user_data where user_id = a;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'ISOLATION FAILED: B deleted A user_data'; end if;
  checks := checks + 1;

  begin
    insert into public.user_data(user_id, data) values (a, '{"secret":"planted"}');
    raise exception 'ISOLATION FAILED: B inserted a row owned by A';
  exception when insufficient_privilege then checks := checks + 1;
  end;

  select count(*) into n from public.shared_notebooks;
  if n <> 0 then raise exception 'ISOLATION FAILED: B can list A shared notebooks'; end if;
  checks := checks + 1;

  update public.shared_notebooks set title = 'hacked' where id = share_id;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'ISOLATION FAILED: B edited A shared notebook'; end if;
  checks := checks + 1;

  delete from public.shared_notebooks where id = share_id;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'ISOLATION FAILED: B deleted A shared notebook'; end if;
  checks := checks + 1;

  begin
    insert into public.shared_notebooks(owner, title, data) values (a, 'planted', '{}');
    raise exception 'ISOLATION FAILED: B created a share owned by A';
  exception when insufficient_privilege then checks := checks + 1;
  end;

  -- B can open A's share only by its exact id, and learns nothing about the owner
  got := public.get_shared_notebook(share_id);
  if got is null or got->>'title' <> 'A shared' or got::text ilike '%' || a::text || '%' then
    raise exception 'ISOLATION FAILED: opening a share by id did not return exactly the snapshot (or leaked the owner)';
  end if;
  checks := checks + 1;
  if public.get_shared_notebook(gen_random_uuid()) is not null then raise exception 'ISOLATION FAILED: a random id returned a share'; end if;
  checks := checks + 1;

  -- AI usage: nobody can write it from the app, and the counter function is not callable by users
  begin
    insert into public.ai_usage(user_id, calls) values (b, 0);
    raise exception 'ISOLATION FAILED: a user wrote their own ai_usage';
  exception when insufficient_privilege then checks := checks + 1;
  end;
  begin
    perform public.take_ai_call(b, 300);
    raise exception 'ISOLATION FAILED: a user called take_ai_call';
  exception when insufficient_privilege then checks := checks + 1;
  end;

  ---------------------------------------------------------------- A's data is still intact, and A can read own AI usage only
  reset role;
  insert into public.ai_usage(user_id, calls) values (a, 5), (b, 7);
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', a::text, true);
  set local role authenticated;
  select count(*) into n from public.user_data where data->>'secret' = 'A';
  if n <> 1 then raise exception 'ISOLATION FAILED: A data was changed by B'; end if;
  checks := checks + 1;
  select count(*) into n from public.ai_usage;
  if n <> 1 then raise exception 'ISOLATION FAILED: A sees % ai_usage rows (expected only their own)', n; end if;
  checks := checks + 1;

  ---------------------------------------------------------------- nobody signed in
  reset role;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  set local role anon;
  -- either the table is not granted to anon at all, or RLS shows it zero rows: both are safe
  begin
    select count(*) into n from public.user_data;
    if n <> 0 then raise exception 'ISOLATION FAILED: anon can read % user_data row(s)', n; end if;
  exception when insufficient_privilege then null;
  end;
  checks := checks + 1;
  begin
    select count(*) into n from public.shared_notebooks;
    if n <> 0 then raise exception 'ISOLATION FAILED: anon can list % shared notebook(s)', n; end if;
  exception when insufficient_privilege then null;
  end;
  checks := checks + 1;
  if public.get_shared_notebook(share_id) is null then raise exception 'ISOLATION FAILED: anon cannot open a share by exact id'; end if;
  checks := checks + 1;

  ---------------------------------------------------------------- crash reports: write-only, own rows only, capped per day
  reset role;
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', b::text, true);
  set local role authenticated;
  insert into public.error_reports(kind, message) values ('zone', 'B crashed');
  checks := checks + 1;
  begin
    insert into public.error_reports(user_id, kind, message) values (a, 'zone', 'planted on A');
    raise exception 'ISOLATION FAILED: B added a report as A';
  exception when insufficient_privilege then checks := checks + 1;
  end;
  select count(*) into n from public.error_reports;
  if n <> 0 then raise exception 'ISOLATION FAILED: a user can read % error report(s)', n; end if;
  checks := checks + 1;
  update public.error_reports set message = 'edited';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'ISOLATION FAILED: a user edited error reports'; end if;
  delete from public.error_reports;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'ISOLATION FAILED: a user deleted error reports'; end if;
  checks := checks + 1;
  begin
    insert into public.error_reports(kind, message) values ('zone', repeat('x', 601));
    raise exception 'ISOLATION FAILED: an oversized report was accepted';
  exception when check_violation then checks := checks + 1;
  end;
  for i in 1..99 loop insert into public.error_reports(kind, message) values ('zone', 'spam ' || i); end loop;
  begin
    insert into public.error_reports(kind, message) values ('zone', 'one too many');
    raise exception 'ISOLATION FAILED: the daily limit on error reports did not apply';
  exception when sqlstate 'P0001' then
    if sqlerrm not like 'Too many error reports%' then raise; end if;
    checks := checks + 1;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  set local role anon;
  begin
    insert into public.error_reports(user_id, kind, message) values (a, 'zone', 'anonymous');
    raise exception 'ISOLATION FAILED: anon added an error report';
  exception when insufficient_privilege then checks := checks + 1;
  end;

  ---------------------------------------------------------------- share comments and expiry
  reset role;
  update public.shared_notebooks set allow_comments = true where id = share_id;
  -- a comment is refused while comments are off elsewhere, accepted here, from anyone holding the code (anon)
  set local role anon;
  if public.add_share_comment(share_id, 'Viewer', 'Nice notes') is not true then raise exception 'ISOLATION FAILED: anon could not comment on a share that allows it'; end if;
  checks := checks + 1;
  if public.add_share_comment(gen_random_uuid(), 'Viewer', 'x') is not false then raise exception 'ISOLATION FAILED: commented on a share that does not exist'; end if;
  checks := checks + 1;
  if public.add_share_comment(share_id, 'Viewer', repeat('x', 501)) is not false then raise exception 'ISOLATION FAILED: an oversized comment was accepted'; end if;
  checks := checks + 1;
  begin
    select count(*) into n from public.share_comments;
    if n <> 0 then raise exception 'ISOLATION FAILED: anon can read % comment(s)', n; end if;
  exception when insufficient_privilege then null;
  end;
  checks := checks + 1;
  begin
    insert into public.share_comments(share_id, body) values (share_id, 'direct');
    raise exception 'ISOLATION FAILED: anon inserted a comment directly';
  exception when insufficient_privilege then checks := checks + 1;
  end;
  -- user B (not the owner) cannot read A's comments; the owner A can
  reset role;
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', b::text, true);
  set local role authenticated;
  select count(*) into n from public.share_comments;
  if n <> 0 then raise exception 'ISOLATION FAILED: B can read % of A''s comment(s)', n; end if;
  checks := checks + 1;
  delete from public.share_comments;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'ISOLATION FAILED: B deleted A''s comments'; end if;
  checks := checks + 1;
  reset role;
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', a::text, true);
  set local role authenticated;
  select count(*) into n from public.share_comments;
  if n <> 1 then raise exception 'ISOLATION FAILED: the owner sees % comment(s), expected 1', n; end if;
  checks := checks + 1;
  -- expiry: an expired share opens as nothing and takes no comments
  reset role;
  update public.shared_notebooks set expires_at = now() - interval '1 minute' where id = share_id;
  set local role anon;
  if public.get_shared_notebook(share_id) is not null then raise exception 'ISOLATION FAILED: an expired share still opened'; end if;
  checks := checks + 1;
  if public.add_share_comment(share_id, 'Viewer', 'late') is not false then raise exception 'ISOLATION FAILED: commented on an expired share'; end if;
  checks := checks + 1;
  reset role;
  -- revoking (deleting) the share deletes its comments
  delete from public.shared_notebooks where id = share_id;
  select count(*) into n from public.share_comments;
  if n <> 0 then raise exception 'ISOLATION FAILED: comments outlived their share'; end if;
  checks := checks + 1;

  reset role;
  -- Roll everything back so the test leaves no users or rows behind.
  raise exception 'ISOLATION OK (all % checks passed, rolled back)', checks;
end $$;
