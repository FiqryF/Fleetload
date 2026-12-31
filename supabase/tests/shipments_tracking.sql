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

set local role authenticated;
do $$
declare
  a uuid;
  a2 uuid;
  a3 uuid;
  s public.shipments;
  l public.shipment_latest_locations;
  token text;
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

  s := public.save_shipment(null,a,'Asal','',-6.9,107.6,'Tujuan','',-6.91,107.62,now(),'',4.2,400);
  if s.status<>'scheduled' or s.driver_id<>driver::uuid then raise exception 'Creation incorrect'; end if;
  if (public.transition_shipment(s.id,'cancel')).status<>'cancelled' then raise exception 'Cancellation failed'; end if;
  s := public.save_shipment(null,a,'Asal','',-6.9,107.6,'Tujuan','',-6.91,107.62,now(),'',4.2,400);
  if (select status from public.fleets where id=f1)<>'in_use' then raise exception 'Vehicle was not committed'; end if;
  begin
    perform public.save_shipment(null,a,'Asal','',-6.9,107.6,'Tujuan','',-6.91,107.62,now(),'',null,null);
    raise exception 'Duplicate shipment accepted';
  exception when check_violation or unique_violation then null; end;
  begin
    perform public.save_shipment(null,a2,'Asal','',-6.9,107.6,'Tujuan','',-6.91,107.62,now(),'',null,null);
    raise exception 'Conflicting driver accepted';
  exception when unique_violation then null; end;
  begin
    update public.fleets set status='available' where id=f1;
    raise exception 'Active vehicle released manually';
  exception when check_violation then null; end;
  begin
    update public.shipments set status='completed' where id=s.id;
    raise exception 'Direct status mutation accepted';
  exception when insufficient_privilege then null; end;
  begin
    perform public.transition_shipment(s.id,'depart');
    raise exception 'Admin departed on behalf of driver';
  exception when insufficient_privilege then null; end;
  begin
    perform public.submit_shipment_location(s.id,-6.9,107.6,10,0,null,clock_timestamp());
    raise exception 'Admin submitted GPS';
  exception when insufficient_privilege then null; end;

  perform set_config('request.jwt.claim.sub',driver,true);
  begin
    perform public.transition_shipment(s.id,'depart');
    raise exception 'Departure without loading accepted';
  exception when check_violation then null; end;
  perform set_config('request.jwt.claim.sub',warehouse,true);
  begin
    perform public.save_shipment(null,a2,'Asal','',-6.9,107.6,'Tujuan','',-6.91,107.62,now(),'',null,null);
    raise exception 'Warehouse scheduled a shipment';
  exception when insufficient_privilege then null; end;
  perform public.transition_physical_operation(a,'begin_loading');
  select unit_qr_code into strict token from public.load_allocation_items where allocation_id=a;
  data := public.verify_qr_loading_scan(a,token,'manual_code');
  if not (data->>'ok')::boolean then raise exception 'Loading failed %',data; end if;
  perform public.transition_physical_operation(a,'complete_loading');
  if (select status from public.shipments where id=s.id)<>'ready_to_depart' then raise exception 'Readiness stale'; end if;
  begin
    perform public.transition_physical_operation(a,'authorize_unloading');
    raise exception 'Legacy unload override accepted';
  exception when check_violation then null; end;

  perform set_config('request.jwt.claim.sub',other,true);
  if exists(select 1 from public.shipments where id=s.id) then raise exception 'Cross-driver shipment read'; end if;
  begin
    perform public.transition_shipment(s.id,'arrive');
    raise exception 'Other driver reported arrival';
  exception when insufficient_privilege then null; end;
  begin
    perform public.submit_shipment_location(s.id,-6.9,107.6,10,0,null,clock_timestamp());
    raise exception 'Other driver submitted GPS';
  exception when insufficient_privilege then null; end;
  perform set_config('request.jwt.claim.sub',driver,true);
  if (public.transition_shipment(s.id,'depart')).status<>'in_transit' then raise exception 'Departure failed'; end if;
  perform public.transition_shipment(s.id,'depart');
  begin
    perform public.submit_shipment_location(s.id,-6.9,107.6,110,null,null,clock_timestamp());
    raise exception 'Poor accuracy accepted';
  exception when invalid_parameter_value then null; end;
  l:=public.submit_shipment_location(s.id,-6.9,107.6,10,2,45,clock_timestamp());
  if l.latitude<>-6.9 or l.heading_degrees<>45 then raise exception 'GPS was not saved'; end if;
  if (public.submit_shipment_location(s.id,-6.89,107.61,10,null,null,l.recorded_at)).location_id<>l.location_id
    then raise exception 'Out-of-order GPS replaced latest'; end if;
  perform set_config('request.jwt.claim.sub',other,true);
  if exists(select 1 from public.shipment_latest_locations where shipment_id=s.id) then
    raise exception 'Cross-driver GPS read'; end if;
  begin
    perform public.shipment_location_history(s.id);
    raise exception 'Cross-driver GPS history read';
  exception when insufficient_privilege then null; end;
  perform set_config('request.jwt.claim.sub',driver,true);
  if (select count(*) from public.shipment_location_history(s.id))<>1 or
    exists(select 1 from public.shipment_location_history(s.id,l.recorded_at,1)) then
    raise exception 'Bounded history or cursor incorrect';
  end if;
  if (public.transition_shipment(s.id,'arrive')).status<>'arrived' then raise exception 'Arrival failed'; end if;
  if exists(select 1 from public.load_allocation_items where allocation_id=a and loading_status='unloaded') then
    raise exception 'Arrival unloaded cargo'; end if;

  perform set_config('request.jwt.claim.sub',warehouse,true);
  perform public.transition_physical_operation(a,'begin_unloading');
  begin
    perform public.transition_physical_operation(a,'complete_unloading');
    raise exception 'Completed before unloading';
  exception when check_violation then null; end;
  data:=public.verify_qr_unloading_scan(a,token,'manual_code');
  if not (data->>'ok')::boolean then raise exception 'Unloading failed %',data; end if;
  perform public.transition_physical_operation(a,'complete_unloading');
  if (select status from public.shipments where id=s.id)<>'completed' or
     (select status from public.load_allocations where id=a)<>'fulfilled' or
     (select status from public.fleets where id=f1)<>'available' or
     (select status from public.cargo_reservations where allocation_id=a)<>'released' then
    raise exception 'Shipment finalization inconsistent';
  end if;
  if (select count(*) from public.shipment_events where shipment_id=s.id)<>6 then
    raise exception 'Timeline incomplete or duplicated'; end if;
  if (select reserved_quantity from public.cargo_active_reservations() r where r.cargo_id=cargo)<>2 then
    raise exception 'Delivered unit returned to the planner'; end if;
  perform set_config('request.jwt.claim.sub',driver,true);
  if (public.shipment_summary(s.id)->>'unloaded')::int<>1 then raise exception 'Driver history unavailable'; end if;
  begin
    perform public.submit_shipment_location(s.id,-6.9,107.6,10,null,null,clock_timestamp());
    raise exception 'GPS accepted after completion';
  exception when check_violation then null; end;

  perform set_config('request.jwt.claim.sub',admin,true);
  perform public.cancel_load_allocation(a2);
  a3:=public.confirm_load_allocation(null,f1,'ep-3d-v1.0.0',2,jsonb_build_array(item),'[]');
  if (select unit_qr_code from public.load_allocation_items where allocation_id=a3)=token then
    raise exception 'Delivered physical unit was reused'; end if;
  if not exists(select 1 from public.shipment_statistics() where status='completed' and total>=1) then
    raise exception 'Global aggregates unavailable'; end if;
end;
$$;
reset role;
rollback;
