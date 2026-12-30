begin;

insert into auth.users (id,email) values
 ('f1000000-0000-4000-8000-000000000001','admin@fleetload.com'),
 ('f1000000-0000-4000-8000-000000000002','petugas@fleetload.com'),
 ('f1000000-0000-4000-8000-000000000003','pengemudi@fleetload.com'),
 ('f1000000-0000-4000-8000-000000000004','inactive@fleetload.test');

insert into public.profiles (id,email,full_name,role,is_active) values
 ('f1000000-0000-4000-8000-000000000001','admin@fleetload.com','Admin uji','admin',true),
 ('f1000000-0000-4000-8000-000000000002','petugas@fleetload.com','Gudang uji','warehouse_staff',true),
 ('f1000000-0000-4000-8000-000000000003','pengemudi@fleetload.com','Pengemudi uji','driver',true),
 ('f1000000-0000-4000-8000-000000000004','inactive@fleetload.test','Pengemudi nonaktif','driver',false);

set local role authenticated;
select set_config('request.jwt.claim.sub','f1000000-0000-4000-8000-000000000001',true);
do $$
begin
  insert into public.fleets (fleet_code,vehicle_name,license_plate,vehicle_type,cargo_length_cm,
    cargo_width_cm,cargo_height_cm,max_payload_kg,assigned_driver_id) values
    ('TEST-01','Armada uji','ZZ 9999 TT','pickup',250,160,100,950,'f1000000-0000-4000-8000-000000000003'),
    ('TEST-02','Armada kedua','ZZ 9998 TT','box_truck',400,180,150,1500,null);
  assert (select volume_m3 = 4 from public.fleets where fleet_code = 'TEST-01');
  assert (select count(*) = 1 from public.fleet_driver_directory());
  assert (select count(*) = 1 from public.profiles);
  begin
    update public.fleets set assigned_driver_id='f1000000-0000-4000-8000-000000000004' where fleet_code='TEST-01';
    raise exception 'Inactive assignment accepted';
  exception when check_violation then null;
  end;
  begin
    update public.fleets set assigned_driver_id='f1000000-0000-4000-8000-000000000002' where fleet_code='TEST-01';
    raise exception 'Non-driver assignment accepted';
  exception when check_violation then null;
  end;
  begin
    update public.fleets set license_plate='ZZ9999TT' where fleet_code='TEST-02';
    raise exception 'Duplicate plate accepted';
  exception when unique_violation then null;
  end;
  begin
    update public.fleets set fleet_code='TEST-01' where fleet_code='TEST-02';
    raise exception 'Duplicate fleet code accepted';
  exception when unique_violation then null;
  end;
  update public.fleets set vehicle_name='Armada diperbarui' where fleet_code='TEST-01';
  update public.fleets set status='in_use' where fleet_code='TEST-01';
  begin
    update public.fleets set is_active=false where fleet_code='TEST-01';
    raise exception 'In-use deactivation accepted';
  exception when check_violation then null;
  end;
  begin
    update public.fleets set status='maintenance' where fleet_code='TEST-01';
    raise exception 'In-use to maintenance accepted';
  exception when check_violation then null;
  end;
  update public.fleets set status='available' where fleet_code='TEST-01';
  update public.fleets set is_active=false where fleet_code='TEST-02';
  update public.fleets set is_active=true where fleet_code='TEST-02';
  assert (select vehicle_name='Armada diperbarui' from public.fleets where fleet_code='TEST-01');
  update public.fleets set is_active=false where fleet_code='TEST-02';
end;
$$;

select set_config('request.jwt.claim.sub','f1000000-0000-4000-8000-000000000002',true);
do $$
begin
  assert (select count(*) = 1 from public.fleets);
  update public.fleets set vehicle_name='Terlarang' where fleet_code='TEST-01';
  assert not found;
  insert into public.cargos (cargo_code,cargo_name,category,length_cm,width_cm,height_cm,weight_kg,quantity,destination)
  values ('C-TEST','Muatan uji','general',50,40,20,7.5,4,'Bandung'),
         ('C-LOCK','Muatan terkunci','fragile',30,20,10,1,1,'Cimahi');
  assert (select status='pending' and total_weight_kg=30 and unit_volume_m3=0.04 and total_volume_m3=0.16
    from public.cargos where cargo_code='C-TEST');
  update public.cargos set quantity=5 where cargo_code='C-TEST';
  assert (select total_weight_kg=37.5 from public.cargos where cargo_code='C-TEST');
  delete from public.cargos where cargo_code='C-TEST';
  assert not found;
  begin
    update public.cargos set status='loaded' where cargo_code='C-TEST';
    raise exception 'Unauthorized cargo status accepted';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.cargos set quantity=0 where cargo_code='C-TEST';
    raise exception 'Invalid quantity accepted';
  exception when check_violation then null;
  end;
  begin
    update public.cargos set cargo_code='C-TEST' where cargo_code='C-LOCK';
    raise exception 'Duplicate cargo code accepted';
  exception when unique_violation then null;
  end;
  begin
    update public.cargos set created_by='f1000000-0000-4000-8000-000000000001' where cargo_code='C-TEST';
    raise exception 'Cargo creator override accepted';
  exception when insufficient_privilege then null;
  end;
end;
$$;

reset role;
update public.cargos set status='allocated' where cargo_code='C-LOCK';
set local role authenticated;
select set_config('request.jwt.claim.sub','f1000000-0000-4000-8000-000000000001',true);
do $$
begin
  update public.cargos set quantity=6 where cargo_code='C-LOCK';
  assert not found;
  delete from public.cargos where cargo_code='C-LOCK';
  assert not found;
  delete from public.cargos where cargo_code='C-TEST';
  assert found;
end;
$$;

select set_config('request.jwt.claim.sub','f1000000-0000-4000-8000-000000000003',true);
do $$
begin
  assert (select count(*)=1 from public.fleets);
  assert (select count(*)=0 from public.cargos);
  update public.fleets set vehicle_name='Terlarang' where fleet_code='TEST-01';
  assert not found;
end;
$$;
select set_config('request.jwt.claim.sub','f1000000-0000-4000-8000-000000000004',true);
do $$ begin assert (select count(*)=0 from public.fleets); end; $$;

reset role;
update public.fleets set status='in_use' where fleet_code='TEST-01';
update public.profiles set is_active=false where id='f1000000-0000-4000-8000-000000000003';
set local role authenticated;
select set_config('request.jwt.claim.sub','f1000000-0000-4000-8000-000000000001',true);
do $$
begin
  update public.fleets set status='available' where fleet_code='TEST-01';
  assert found;
  begin
    update public.fleets set status='in_use' where fleet_code='TEST-01';
    raise exception 'Inactive driver can dispatch';
  exception when check_violation then null;
  end;
  update public.fleets set assigned_driver_id=null where fleet_code='TEST-01';
  assert found;
end;
$$;
reset role;
set local role anon;
do $$
begin
  begin
    perform 1 from public.fleets;
    raise exception 'Anonymous fleet access accepted';
  exception when insufficient_privilege then null;
  end;
end;
$$;

rollback;


