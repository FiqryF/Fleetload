begin;
insert into auth.users(id,email) values
 ('e5000000-0000-4000-8000-000000000001','shipment-admin@local.test'),
 ('e5000000-0000-4000-8000-000000000002','shipment-gudang@local.test'),
 ('e5000000-0000-4000-8000-000000000003','shipment-driver@local.test'),
 ('e5000000-0000-4000-8000-000000000004','shipment-other@local.test');
insert into public.profiles(id,email,full_name,role,is_active) values
 ('e5000000-0000-4000-8000-000000000001','shipment-admin@local.test','Admin Uji','admin',true),
 ('e5000000-0000-4000-8000-000000000002','shipment-gudang@local.test','Gudang Uji','warehouse_staff',true),
 ('e5000000-0000-4000-8000-000000000003','shipment-driver@local.test','Pengemudi Uji','driver',true),
 ('e5000000-0000-4000-8000-000000000004','shipment-other@local.test','Pengemudi Lain','driver',true);
insert into public.fleets(id,fleet_code,vehicle_name,license_plate,vehicle_type,cargo_length_cm,cargo_width_cm,
 cargo_height_cm,max_payload_kg,assigned_driver_id,created_by) values
 ('e5000000-0000-4000-8001-000000000001','SHIP-F1','Truk contoh 1','D 2501 SH','box_truck',300,180,180,2000,
 'e5000000-0000-4000-8000-000000000003','e5000000-0000-4000-8000-000000000001'),
 ('e5000000-0000-4000-8001-000000000002','SHIP-F2','Truk contoh 2','D 2502 SH','box_truck',300,180,180,2000,
 'e5000000-0000-4000-8000-000000000003','e5000000-0000-4000-8000-000000000001');
insert into public.cargos(id,cargo_code,cargo_name,category,length_cm,width_cm,height_cm,weight_kg,quantity,
 destination,created_by) values
 ('e5000000-0000-4000-8002-000000000001','SHIP-C1','Peti contoh','general',80,80,40,12,2,
 'Bandung','e5000000-0000-4000-8000-000000000001');

insert into auth.users(id,email) values ('e5000000-0000-4000-8000-000000000005','unprovisioned-report@local.test');

set local role authenticated;
do $$
declare
  a uuid;
  a2 uuid;
  data jsonb;
  admin constant text := 'e5000000-0000-4000-8000-000000000001';
  warehouse constant text := 'e5000000-0000-4000-8000-000000000002';
  driver constant text := 'e5000000-0000-4000-8000-000000000003';
  other constant text := 'e5000000-0000-4000-8000-000000000004';
  f1 constant uuid := 'e5000000-0000-4000-8001-000000000001';
  f2 constant uuid := 'e5000000-0000-4000-8001-000000000002';
  cargo constant uuid := 'e5000000-0000-4000-8002-000000000001';
  item jsonb := jsonb_build_object('placement_id','p1','cargo_id',cargo,
    'cargo_unit_index',1,'position_x_cm',0,'position_y_cm',0,'position_z_cm',0,
    'placed_width_cm',80,'placed_height_cm',40,'placed_length_cm',80,
    'orientation','WHL','loading_order',1);
begin
  perform set_config('request.jwt.claim.sub',admin,true);
  a := public.confirm_load_allocation(null,f1,'ep-3d-v1.0.0',2,jsonb_build_array(item),'[]');
  a2 := public.confirm_load_allocation(null,f2,'ep-3d-v1.0.0',2,
    jsonb_build_array(item||'{"cargo_unit_index":2}'::jsonb),'[]');
  begin
    perform public.save_shipment(null,gen_random_uuid(),'Asal','',-6.9,107.6,'Tujuan','',-6.91,107.62,now(),'',null,null);
    raise exception 'Missing allocation accepted';
  exception when check_violation then null; end;
  begin
    perform public.save_shipment(null,a,'Asal','',100,107.6,'Tujuan','',-6.91,107.62,now(),'',null,null);
    raise exception 'Invalid point accepted';
  exception when check_violation then null; end;
  update public.fleets set assigned_driver_id=null where id=f2;
  begin
    perform public.save_shipment(null,a2,'Asal','',-6.9,107.6,'Tujuan','',-6.91,107.62,now(),'',null,null);
    raise exception 'Unassigned shipment accepted';
  exception when check_violation then null; end;
  update public.fleets set assigned_driver_id=driver::uuid where id=f2;

  perform public.save_shipment(null,a,'Gudang Bandung','',-6.9,107.6,'Garut','',-7.2,107.9,'2030-01-01 17:00:00+00','',null,null);
  data:=public.operations_dashboard();
  assert (data#>>'{fleet,in_use}')::int>=1;
  assert (data#>>'{cargo,allocated}')::int>=2;
  assert (data#>>'{qr,pending}')::int>=2;
  assert (data#>>'{allocations,weight}')::numeric>0;
  data:=public.operational_report('fleet',p_search=>'SHIP-F',p_limit=>1);
  assert data#>>'{summary,total}'='2';
  assert jsonb_array_length(data->'rows')=1;
  data:=public.operational_report('fleet',p_search=>'SHIP-F',p_offset=>1,p_limit=>1);
  assert data#>>'{summary,total}'='2';
  assert jsonb_array_length(data->'rows')=1;
  data:=public.operational_report('shipment','2030-01-02','2030-01-02','scheduled','Garut',f1);
  assert data#>>'{summary,total}'='1';
  assert public.operational_report('shipment','2030-01-01','2030-01-01',p_search=>'Garut')#>>'{summary,total}'='0';
  data:=public.operational_report('cargo',p_search=>'SHIP-C1');
  assert data#>>'{summary,units}'='2';
  assert (data#>>'{summary,weight}')::numeric=24;
  assert (public.operational_report('allocation',p_vehicle=>f1)#>>'{summary,volume_pct}')::numeric>0;
  perform set_config('request.jwt.claim.sub',warehouse,true);
  assert jsonb_array_length(public.operations_dashboard()->'tasks')>0;
  begin
    perform public.operational_report('fleet');
    raise exception 'Warehouse accessed admin report';
  exception when insufficient_privilege then null; end;
  perform set_config('request.jwt.claim.sub',driver,true);
  data:=public.operations_dashboard();
  assert data->'cargo'='null'::jsonb;
  assert jsonb_array_length(data->'trips')=1;
  assert data#>>'{trips,0,destination}'='Garut';
  perform set_config('request.jwt.claim.sub',other,true);
  assert jsonb_array_length(public.operations_dashboard()->'trips')=0;
  begin
    perform public.operational_report('shipment');
    raise exception 'Driver accessed admin report';
  exception when insufficient_privilege then null; end;
  perform set_config('request.jwt.claim.sub','e5000000-0000-4000-8000-000000000005',true);
  assert (select count(*) from public.fleets)=0;
  assert (select count(*) from public.cargos)=0;
  assert (select count(*) from public.shipments)=0;
  begin
    perform public.operations_dashboard();
    raise exception 'Unprovisioned identity accessed operations dashboard';
  exception when insufficient_privilege then null; end;
  begin
    perform public.operational_report('fleet');
    raise exception 'Unprovisioned identity accessed reporting';
  exception when insufficient_privilege then null; end;
end;
$$;
rollback;
