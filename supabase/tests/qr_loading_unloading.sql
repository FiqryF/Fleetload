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
  v_res jsonb;
  v_cargo_base_status text;
  v_cargo_top_status text;
  v_log_count integer;
begin
  -- Legacy upgrade coverage. The successor suite tests the versioned unit contract.
  if to_regclass('public.cargo_units') is not null then
    return;
  end if;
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

  -- TEST 1: Auto-generated deterministic QR codes.
  select qr_code into v_qr_base from public.load_allocation_items where allocation_id = v_alloc_id and placement_id = 'p-base-1';
  select qr_code into v_qr_top from public.load_allocation_items where allocation_id = v_alloc_id and placement_id = 'p-top-1';
  if v_qr_base not like 'FLQR:%:001:QR-BASE#1' or v_qr_top not like 'FLQR:%:002:QR-TOP#1' then
    raise exception 'Unexpected QR codes: %, %', v_qr_base, v_qr_top;
  end if;

  -- Switch to warehouse staff for loading verification.
  set local "request.jwt.claim.sub" = 'd4000000-0000-4000-8000-000000000002';

  -- TEST 2: Support dependency check rejects upper box before base is loaded.
  v_res := public.verify_qr_loading_scan(v_alloc_id, v_qr_top, 'qr_camera', 'try top first');
  if (v_res->>'ok')::boolean or v_res->>'code' <> 'SUPPORT_NOT_LOADED' or (v_res->>'blocking_loading_order')::int <> 1 then
    raise exception 'Expected SUPPORT_NOT_LOADED, got %', v_res;
  end if;

  -- TEST 3: Wrong QR rejected and logged.
  v_res := public.verify_qr_loading_scan(v_alloc_id, 'FLQR:UNKNOWN:999:BAD#1', 'manual_code', '');
  if (v_res->>'ok')::boolean or v_res->>'code' <> 'CODE_NOT_IN_ALLOCATION' then
    raise exception 'Expected CODE_NOT_IN_ALLOCATION, got %', v_res;
  end if;

  -- TEST 4: Load base unit via cargo-level FLCGO QR.
  v_res := public.verify_qr_loading_scan(v_alloc_id, 'FLCGO:QR-BASE', 'qr_camera', '');
  if not (v_res->>'ok')::boolean or (v_res->>'loaded_count')::int <> 1 then
    raise exception 'Expected base unit loaded, got %', v_res;
  end if;

  -- Partial allocation (1/2) must NOT mark QR-BASE cargo as 'loaded'.
  select status into v_cargo_base_status from public.cargos where id = 'c4000000-0000-4000-8000-000000000001';
  if v_cargo_base_status <> 'pending' then
    raise exception 'Partial cargo QR-BASE must remain pending, got %', v_cargo_base_status;
  end if;

  -- TEST 5: Duplicate load scan rejected.
  v_res := public.verify_qr_loading_scan(v_alloc_id, v_qr_base, 'manual_code', '');
  if (v_res->>'ok')::boolean or v_res->>'code' <> 'DUPLICATE_LOAD' then
    raise exception 'Expected DUPLICATE_LOAD, got %', v_res;
  end if;

  -- TEST 6: Cancellation must fail once physical loading has started.
  begin
    perform public.cancel_load_allocation(v_alloc_id);
    raise exception 'Cancellation should have been rejected after loading started';
  exception when check_violation then
    null;
  end;

  -- Load top fragile unit (full quantity 1/1 -> cargo status becomes 'loaded').
  v_res := public.verify_qr_loading_scan(v_alloc_id, v_qr_top, 'qr_camera', 'hati-hati');
  if not (v_res->>'ok')::boolean or (v_res->>'loaded_count')::int <> 2 then
    raise exception 'Expected top unit loaded, got %', v_res;
  end if;
  select status into v_cargo_top_status from public.cargos where id = 'c4000000-0000-4000-8000-000000000002';
  if v_cargo_top_status <> 'loaded' then
    raise exception 'Full cargo QR-TOP should be loaded, got %', v_cargo_top_status;
  end if;

  -- TEST 7: Assigned driver cannot call loading RPC.
  set local "request.jwt.claim.sub" = 'd4000000-0000-4000-8000-000000000003';
  begin
    perform public.verify_qr_loading_scan(v_alloc_id, v_qr_base, 'manual_code', '');
    raise exception 'Driver must not call verify_qr_loading_scan';
  exception when insufficient_privilege then
    null;
  end;

  -- TEST 8: Unassigned driver B cannot unload or read audit logs.
  set local "request.jwt.claim.sub" = 'd4000000-0000-4000-8000-000000000004';
  begin
    perform public.verify_qr_unloading_scan(v_alloc_id, v_qr_top, 'manual_code', '');
    raise exception 'Unassigned driver B must not unload';
  exception when insufficient_privilege then
    null;
  end;
  select count(*)::int into v_log_count from public.qr_scan_logs where allocation_id = v_alloc_id;
  if v_log_count <> 0 then
    raise exception 'Unassigned driver B must see 0 logs, saw %', v_log_count;
  end if;

  -- TEST 9: Assigned driver A unloads (reverse support order enforced).
  set local "request.jwt.claim.sub" = 'd4000000-0000-4000-8000-000000000003';
  v_res := public.verify_qr_unloading_scan(v_alloc_id, v_qr_base, 'qr_camera', '');
  if (v_res->>'ok')::boolean or v_res->>'code' <> 'UPPER_CARGO_STILL_LOADED' or (v_res->>'blocking_loading_order')::int <> 2 then
    raise exception 'Expected UPPER_CARGO_STILL_LOADED, got %', v_res;
  end if;

  -- Unload top first, then base.
  v_res := public.verify_qr_unloading_scan(v_alloc_id, 'FLCGO:QR-TOP', 'qr_camera', '');
  if not (v_res->>'ok')::boolean or (v_res->>'unloaded_count')::int <> 1 then
    raise exception 'Expected top unloaded, got %', v_res;
  end if;
  select status into v_cargo_top_status from public.cargos where id = 'c4000000-0000-4000-8000-000000000002';
  if v_cargo_top_status <> 'unloaded' then
    raise exception 'Full cargo QR-TOP should be unloaded, got %', v_cargo_top_status;
  end if;

  v_res := public.verify_qr_unloading_scan(v_alloc_id, v_qr_base, 'manual_code', 'selesai');
  if not (v_res->>'ok')::boolean or (v_res->>'unloaded_count')::int <> 2 then
    raise exception 'Expected base unloaded, got %', v_res;
  end if;

  -- Duplicate unload rejected.
  v_res := public.verify_qr_unloading_scan(v_alloc_id, v_qr_base, 'manual_code', '');
  if (v_res->>'ok')::boolean or v_res->>'code' <> 'DUPLICATE_UNLOAD' then
    raise exception 'Expected DUPLICATE_UNLOAD, got %', v_res;
  end if;

  -- Assigned driver A can read logs for their own allocation (9 total scans).
  select count(*)::int into v_log_count from public.qr_scan_logs where allocation_id = v_alloc_id;
  if v_log_count <> 9 then
    raise exception 'Expected 9 audit logs visible to assigned driver A, got %', v_log_count;
  end if;

  -- TEST 10: Direct mutation of qr_scan_logs and load_allocation_items is denied.
  begin
    insert into public.qr_scan_logs (allocation_id, scan_type, scan_result, verification_method, scanned_code)
    values (v_alloc_id, 'load', 'accepted', 'manual_code', 'BYPASS');
    raise exception 'Direct insert into qr_scan_logs must fail';
  exception when insufficient_privilege then
    null;
  end;

  begin
    update public.load_allocation_items set loading_status = 'pending' where allocation_id = v_alloc_id;
    raise exception 'Direct update of load_allocation_items must fail';
  exception when insufficient_privilege then
    null;
  end;
end;
$$;

rollback;
