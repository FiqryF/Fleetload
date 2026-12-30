begin;

-- Setup isolated test accounts and domain data inside a rolled-back transaction.
insert into auth.users (id, email) values
  ('d4000000-0000-4000-8000-000000000001', 'qr-admin@test.local'),
  ('d4000000-0000-4000-8000-000000000002', 'qr-warehouse@test.local'),
  ('d4000000-0000-4000-8000-000000000003', 'qr-driver-a@test.local'),
  ('d4000000-0000-4000-8000-000000000004', 'qr-driver-b@test.local');

insert into public.profiles (id, email, full_name, role, is_active) values
  ('d4000000-0000-4000-8000-000000000001', 'qr-admin@test.local', 'Admin QR', 'admin', true),
  ('d4000000-0000-4000-8000-000000000002', 'qr-warehouse@test.local', 'Petugas QR', 'warehouse_staff', true),
  ('d4000000-0000-4000-8000-000000000003', 'qr-driver-a@test.local', 'Pengemudi A', 'driver', true),
  ('d4000000-0000-4000-8000-000000000004', 'qr-driver-b@test.local', 'Pengemudi B', 'driver', true);

insert into public.fleets (
  id, fleet_code, vehicle_name, license_plate, vehicle_type,
  cargo_length_cm, cargo_width_cm, cargo_height_cm, max_payload_kg, assigned_driver_id, created_by
) values (
  'e4000000-0000-4000-8000-000000000001', 'QR-FLT-01', 'Box QR Test', 'D 9401 QR', 'box_truck',
  300, 180, 180, 2000, 'd4000000-0000-4000-8000-000000000003', 'd4000000-0000-4000-8000-000000000001'
);

-- Cargo A (qty 2, stackable) and Cargo B (qty 1, fragile, stacked on Cargo A).
insert into public.cargos (
  id, cargo_code, cargo_name, category, length_cm, width_cm, height_cm,
  weight_kg, quantity, is_fragile, is_stackable, allow_rotation, destination, created_by
) values
  ('c4000000-0000-4000-8000-000000000001', 'QR-BASE', 'Peti Dasar', 'industrial', 100, 100, 50, 40, 2, false, true, false, 'Bandung', 'd4000000-0000-4000-8000-000000000001'),
  ('c4000000-0000-4000-8000-000000000002', 'QR-TOP', 'Monitor Atas', 'fragile', 80, 80, 40, 15, 1, true, false, false, 'Bandung', 'd4000000-0000-4000-8000-000000000001');

-- Act as admin for allocation confirmation.
set local role authenticated;
set local "request.jwt.claim.sub" = 'd4000000-0000-4000-8000-000000000001';

-- Confirm allocation: unit #1 = QR-BASE#1 (y=0), unit #2 = QR-TOP#1 (y=50 resting on QR-BASE#1).
-- Notice only 1 of 2 units of QR-BASE is allocated (partial allocation!).
do $$
declare
  v_alloc_id uuid;
  v_qr_base text;
  v_qr_top text;
  original_qr text;
  v_res jsonb;
  v_cargo_base_status text;
  v_cargo_top_status text;
  v_log_count integer;
begin
  v_alloc_id := public.confirm_load_allocation(
    null,
    'e4000000-0000-4000-8000-000000000001',
    'ep-3d-v1.0.0',
    5,
    jsonb_build_array(
      jsonb_build_object(
        'placement_id', 'p-base-1',
        'cargo_id', 'c4000000-0000-4000-8000-000000000001',
        'cargo_unit_index', 1,
        'position_x_cm', 0, 'position_y_cm', 0, 'position_z_cm', 0,
        'placed_width_cm', 100, 'placed_height_cm', 50, 'placed_length_cm', 100,
        'orientation', 'WHL', 'loading_order', 1
      ),
      jsonb_build_object(
        'placement_id', 'p-top-1',
        'cargo_id', 'c4000000-0000-4000-8000-000000000002',
        'cargo_unit_index', 1,
        'position_x_cm', 0, 'position_y_cm', 50, 'position_z_cm', 0,
        'placed_width_cm', 80, 'placed_height_cm', 40, 'placed_length_cm', 80,
        'orientation', 'WHL', 'loading_order', 2
      )
    ),
    '[]'::jsonb
  );
  select unit_qr_code into strict original_qr from public.load_allocation_items where allocation_id=v_alloc_id and placement_id='p-base-1';
  perform public.cancel_load_allocation(v_alloc_id);
  v_alloc_id := public.confirm_load_allocation(
    null,
    'e4000000-0000-4000-8000-000000000001',
    'ep-3d-v1.0.0',
    5,
    jsonb_build_array(
      jsonb_build_object(
        'placement_id', 'p-base-1',
        'cargo_id', 'c4000000-0000-4000-8000-000000000001',
        'cargo_unit_index', 1,
        'position_x_cm', 0, 'position_y_cm', 0, 'position_z_cm', 0,
        'placed_width_cm', 100, 'placed_height_cm', 50, 'placed_length_cm', 100,
        'orientation', 'WHL', 'loading_order', 1
      ),
      jsonb_build_object(
        'placement_id', 'p-top-1',
        'cargo_id', 'c4000000-0000-4000-8000-000000000002',
        'cargo_unit_index', 1,
        'position_x_cm', 0, 'position_y_cm', 50, 'position_z_cm', 0,
        'placed_width_cm', 80, 'placed_height_cm', 40, 'placed_length_cm', 80,
        'orientation', 'WHL', 'loading_order', 2
      )
    ),
    '[]'::jsonb
  );

  select unit_qr_code into strict v_qr_base from public.load_allocation_items where allocation_id=v_alloc_id and placement_id='p-base-1';
  select unit_qr_code into strict v_qr_top from public.load_allocation_items where allocation_id=v_alloc_id and placement_id='p-top-1';
  assert v_qr_base = original_qr;
  assert v_qr_base like 'FLEETLOAD:v1:%' and v_qr_top <> v_qr_base;
  begin
    perform public.transition_physical_operation(v_alloc_id,'begin_loading');
    raise exception 'Admin could start physical operation';
  exception when insufficient_privilege then null; end;
  set local "request.jwt.claim.sub" = 'd4000000-0000-4000-8000-000000000003';
  begin
    perform public.verify_qr_unloading_scan(v_alloc_id,v_qr_top);
    raise exception 'Driver could verify physical operation';
  exception when insufficient_privilege then null; end;
  set local "request.jwt.claim.sub" = 'd4000000-0000-4000-8000-000000000002';
  perform public.transition_physical_operation(v_alloc_id,'begin_loading');
  begin
    perform public.transition_physical_operation(v_alloc_id,'complete_loading');
    raise exception 'Premature completion';
  exception when check_violation then null; end;
  assert public.verify_qr_loading_scan(v_alloc_id,'FLCGO:QR-BASE')->>'code'='CODE_NOT_IN_ALLOCATION';
  assert public.verify_qr_loading_scan(v_alloc_id,v_qr_top)->>'code'='SUPPORT_NOT_LOADED';
  v_res := public.verify_qr_loading_scan(v_alloc_id,v_qr_base,'manual_code','','ff000000-0000-4000-8000-000000000001');
  assert v_res->>'code'='LOADED';
  assert public.verify_qr_loading_scan(v_alloc_id,v_qr_base,'manual_code','','ff000000-0000-4000-8000-000000000001')->>'log_id'=v_res->>'log_id';
  assert public.verify_qr_loading_scan(v_alloc_id,v_qr_base)->>'code'='DUPLICATE_LOAD';
  assert public.verify_qr_loading_scan(v_alloc_id,v_qr_top)->>'loaded_count'='2';
  perform public.transition_physical_operation(v_alloc_id,'complete_loading');
  begin
    perform public.verify_qr_unloading_scan(v_alloc_id,v_qr_top);
    raise exception 'Premature unloading';
  exception when check_violation then null; end;
  perform public.transition_physical_operation(v_alloc_id,'authorize_unloading');
  perform public.transition_physical_operation(v_alloc_id,'begin_unloading');
  assert public.verify_qr_unloading_scan(v_alloc_id,v_qr_base)->>'code'='UPPER_CARGO_STILL_LOADED';
  assert public.verify_qr_unloading_scan(v_alloc_id,v_qr_top)->>'code'='UNLOADED';
  assert public.verify_qr_unloading_scan(v_alloc_id,v_qr_top)->>'code'='DUPLICATE_UNLOAD';
  assert public.verify_qr_unloading_scan(v_alloc_id,v_qr_base)->>'unloaded_count'='2';
  assert public.transition_physical_operation(v_alloc_id,'complete_unloading')='unloading_completed';
  assert (select count(*) from public.qr_scan_logs where allocation_id=v_alloc_id and scan_result='accepted')=4;
  assert (select status from public.cargos where cargo_code='QR-BASE')='pending';
  assert (select status from public.cargos where cargo_code='QR-TOP')='unloaded';
end;
$$;
rollback;
