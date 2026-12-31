-- Run as the database owner against a disposable test database after the migration.
begin;

insert into auth.users (id, email) values
  ('10000000-0000-4000-a000-000000000001', 'test-admin@fleetload.example'),
  ('10000000-0000-4000-a000-000000000002', 'test-driver@fleetload.example'),
  ('10000000-0000-4000-a000-000000000003', 'test-unprovisioned@fleetload.example');

insert into public.profiles (id, email, full_name, role, is_active) values
  ('10000000-0000-4000-a000-000000000001', 'test-admin@fleetload.example', 'Admin Uji', 'admin', true),
  ('10000000-0000-4000-a000-000000000002', 'test-driver@fleetload.example', 'Pengemudi Uji', 'driver', false);

set local role anon;
do $$
begin
  begin
    perform id from public.profiles;
    raise exception 'Anonymous SELECT unexpectedly succeeded';
  exception when insufficient_privilege then null;
  end;
end;
$$;

reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '10000000-0000-4000-a000-000000000001', true);
do $$
declare
  affected integer;
begin
  if (select count(*) from public.profiles) <> 1 then
    raise exception 'Authenticated user must only see their own profile';
  end if;
  update public.profiles set full_name = 'Admin Uji Baru';
  get diagnostics affected = row_count;
  if affected <> 1 then raise exception 'Own profile should be editable'; end if;

  update public.profiles set phone = '000'
    where id = '10000000-0000-4000-a000-000000000002';
  get diagnostics affected = row_count;
  if affected <> 0 then raise exception 'Other account profile was editable'; end if;

  begin
    update public.profiles set role = 'driver';
    raise exception 'Self-role change unexpectedly succeeded';
  exception when insufficient_privilege then null;
  end;

  begin
    update public.profiles set is_active = false;
    raise exception 'Self-activation change unexpectedly succeeded';
  exception when insufficient_privilege then null;
  end;
end;
$$;

select set_config('request.jwt.claim.sub', '10000000-0000-4000-a000-000000000002', true);
do $$
declare
  affected integer;
begin
  if (select is_active from public.profiles) is distinct from false then
    raise exception 'Inactive user must be able to read their activation status';
  end if;
  update public.profiles set phone = '000';
  get diagnostics affected = row_count;
  if affected <> 0 then raise exception 'Inactive user could edit their profile'; end if;
end;
$$;

-- A confirmed Auth identity without a FleetLoad profile still has no role.
select set_config('request.jwt.claim.sub', '10000000-0000-4000-a000-000000000003', true);
select set_config('request.jwt.claims',
  '{"sub":"10000000-0000-4000-a000-000000000003","role":"authenticated","user_metadata":{"role":"admin","is_active":true}}', true);
do $$
declare
  requested_role public.fleetload_role;
begin
  if exists (select 1 from public.profiles) then
    raise exception 'Unprovisioned identity accessed profiles';
  end if;
  foreach requested_role in array enum_range(null::public.fleetload_role) loop
    begin
      insert into public.profiles(id,email,full_name,role,is_active)
      values (auth.uid(),'test-unprovisioned@fleetload.example','Test account',requested_role,true);
      raise exception 'Unprovisioned identity created a profile';
    exception when insufficient_privilege then null;
    end;
  end loop;
end;
$$;
rollback;
