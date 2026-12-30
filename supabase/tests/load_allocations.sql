begin;

insert into auth.users (id, email) values
  ('a1000000-0000-4000-8000-000000000001', 'alloc-admin@fleetload.test'),
  ('a1000000-0000-4000-8000-000000000002', 'alloc-wh@fleetload.test'),
  ('a1000000-0000-4000-8000-000000000003', 'alloc-drv1@fleetload.test'),
  ('a1000000-0000-4000-8000-000000000004', 'alloc-drv2@fleetload.test');

insert into public.profiles (id, email, full_name, role, is_active) values
  ('a1000000-0000-4000-8000-000000000001', 'alloc-admin@fleetload.test', 'Admin Alokasi', 'admin', true),
  ('a1000000-0000-4000-8000-000000000002', 'alloc-wh@fleetload.test', 'Gudang Alokasi', 'warehouse_staff', true),
  ('a1000000-0000-4000-8000-000000000003', 'alloc-drv1@fleetload.test', 'Pengemudi Satu', 'driver', true),
  ('a1000000-0000-4000-8000-000000000004', 'alloc-drv2@fleetload.test', 'Pengemudi Dua', 'driver', true);

-- Seed fleets and cargos as migration owner before switching to authenticated role.
insert into public.fleets (id, fleet_code, vehicle_name, license_plate, vehicle_type,
  cargo_length_cm, cargo_width_cm, cargo_height_cm, max_payload_kg, assigned_driver_id, created_by) values
  ('f2000000-0000-4000-8000-000000000001', 'ALF-01', 'Box Uji Satu', 'AA 1001 AL', 'box_truck', 200, 100, 100, 100, 'a1000000-0000-4000-8000-000000000003', 'a1000000-0000-4000-8000-000000000001'),
  ('f2000000-0000-4000-8000-000000000002', 'ALF-02', 'Box Uji Dua', 'AA 1002 AL', 'box_truck', 200, 100, 100, 100, 'a1000000-0000-4000-8000-000000000004', 'a1000000-0000-4000-8000-000000000001');

insert into public.cargos (id, cargo_code, cargo_name, category, length_cm, width_cm, height_cm,
  weight_kg, quantity, is_fragile, is_stackable, allow_rotation, destination, created_by) values
  -- C1: 10 stackable rotatable units (50x50x50, 10kg)
  ('c2000000-0000-4000-8000-000000000001', 'ALC-01', 'Karton Standar', 'general', 50, 50, 50, 10, 10, false, true, true, 'Bandung', 'a1000000-0000-4000-8000-000000000001'),
  -- C2: fragile upright-only (40x30x50, 5kg)
  ('c2000000-0000-4000-8000-000000000002', 'ALC-02', 'Kaca Fragile', 'fragile', 40, 30, 50, 5, 2, true, false, true, 'Cimahi', 'a1000000-0000-4000-8000-000000000001'),
  -- C3: non-stackable, non-rotatable (60x40x30, 8kg)
  ('c2000000-0000-4000-8000-000000000003', 'ALC-03', 'Mesin Non-Tumpuk', 'industrial', 60, 40, 30, 8, 2, false, false, false, 'Jakarta', 'a1000000-0000-4000-8000-000000000001'),
  -- C4: wide bridge box (100x50x50, 12kg) for multi-surface support test
  ('c2000000-0000-4000-8000-000000000004', 'ALC-04', 'Peti Jembatan', 'general', 50, 100, 50, 12, 1, false, true, true, 'Surabaya', 'a1000000-0000-4000-8000-000000000001');

set local role authenticated;
select set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000001', true);

-- Test 1: Direct client mutation must be rejected (42501).
do $$
begin
  begin
    insert into public.load_allocations (fleet_id, algorithm_version, fleet_dimension_snapshot,
      max_payload_snapshot_kg, selected_quantity, allocated_quantity, unallocated_quantity,
      allocated_weight_kg, allocated_volume_m3, volume_utilization_percent, weight_utilization_percent)
    values ('f2000000-0000-4000-8000-000000000001', 'test', '{}'::jsonb, 100, 0, 0, 0, 0, 0, 0, 0);
    raise exception 'Direct insert into load_allocations should fail';
  exception when insufficient_privilege then null;
  end;
end $$;

-- Test 2: Save draft, update draft, verify NO cargo reservation created.
do $$
declare
  v_draft uuid;
  v_items jsonb;
begin
  v_items := jsonb_build_array(
    jsonb_build_object(
      'placement_id','c2000000-0000-4000-8000-000000000001#1',
      'cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',1,
      'position_x_cm',0,'position_y_cm',0,'position_z_cm',0,
      'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,
      'orientation','WHL','loading_order',1
    )
  );
  v_draft := public.save_load_allocation_draft(
    null, 'f2000000-0000-4000-8000-000000000001', 'ep-3d-v1.0.0', 12, v_items, '[]'::jsonb
  );
  assert (select status = 'draft' and allocated_quantity = 1 from public.load_allocations where id = v_draft);
  assert (select count(*) = 0 from public.cargo_reservations);

  -- Recalculate draft with 2 items.
  v_items := v_items || jsonb_build_array(
    jsonb_build_object(
      'placement_id','c2000000-0000-4000-8000-000000000001#2',
      'cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',2,
      'position_x_cm',50,'position_y_cm',0,'position_z_cm',0,
      'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,
      'orientation','WHL','loading_order',2
    )
  );
  perform public.save_load_allocation_draft(
    v_draft, 'f2000000-0000-4000-8000-000000000001', 'ep-3d-v1.0.0', 14, v_items, '[]'::jsonb
  );
  assert (select allocated_quantity = 2 from public.load_allocations where id = v_draft);
end $$;

-- Test 3: Server-side validation rejects invalid placements atomically.
do $$
begin
  -- 3a: Out of bounds
  begin
    perform public.confirm_load_allocation(null, 'f2000000-0000-4000-8000-000000000001', 'test', 1,
      jsonb_build_array(jsonb_build_object(
        'placement_id','p1','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',1,
        'position_x_cm',60,'position_y_cm',0,'position_z_cm',0,
        'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,
        'orientation','WHL','loading_order',1)), '[]'::jsonb);
    raise exception 'Out-of-bounds placement accepted';
  exception when check_violation then null;
  end;

  -- 3b: AABB collision
  begin
    perform public.confirm_load_allocation(null, 'f2000000-0000-4000-8000-000000000001', 'test', 1,
      jsonb_build_array(
        jsonb_build_object('placement_id','p1','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',1,
          'position_x_cm',0,'position_y_cm',0,'position_z_cm',0,'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',1),
        jsonb_build_object('placement_id','p2','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',2,
          'position_x_cm',25,'position_y_cm',0,'position_z_cm',0,'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',2)
      ), '[]'::jsonb);
    raise exception 'Colliding placement accepted';
  exception when check_violation then null;
  end;

  -- 3c: Non-rotatable cargo rotated
  begin
    perform public.confirm_load_allocation(null, 'f2000000-0000-4000-8000-000000000001', 'test', 1,
      jsonb_build_array(jsonb_build_object(
        'placement_id','p1','cargo_id','c2000000-0000-4000-8000-000000000003','cargo_unit_index',1,
        'position_x_cm',0,'position_y_cm',0,'position_z_cm',0,
        'placed_width_cm',60,'placed_height_cm',30,'placed_length_cm',40,
        'orientation','LHW','loading_order',1)), '[]'::jsonb);
    raise exception 'Illegal rotation accepted';
  exception when check_violation then null;
  end;

  -- 3d: Fragile cargo tipped sideways
  begin
    perform public.confirm_load_allocation(null, 'f2000000-0000-4000-8000-000000000001', 'test', 1,
      jsonb_build_array(jsonb_build_object(
        'placement_id','p1','cargo_id','c2000000-0000-4000-8000-000000000002','cargo_unit_index',1,
        'position_x_cm',0,'position_y_cm',0,'position_z_cm',0,
        'placed_width_cm',50,'placed_height_cm',30,'placed_length_cm',40,
        'orientation','HWL','loading_order',1)), '[]'::jsonb);
    raise exception 'Tipped fragile cargo accepted';
  exception when check_violation then null;
  end;

  -- 3e: Stacked on fragile
  begin
    perform public.confirm_load_allocation(null, 'f2000000-0000-4000-8000-000000000001', 'test', 1,
      jsonb_build_array(
        jsonb_build_object('placement_id','p1','cargo_id','c2000000-0000-4000-8000-000000000002','cargo_unit_index',1,
          'position_x_cm',0,'position_y_cm',0,'position_z_cm',0,'placed_width_cm',30,'placed_height_cm',50,'placed_length_cm',40,'orientation','WHL','loading_order',1),
        jsonb_build_object('placement_id','p2','cargo_id','c2000000-0000-4000-8000-000000000002','cargo_unit_index',2,
          'position_x_cm',0,'position_y_cm',50,'position_z_cm',0,'placed_width_cm',30,'placed_height_cm',50,'placed_length_cm',40,'orientation','WHL','loading_order',2)
      ), '[]'::jsonb);
    raise exception 'Stacking on fragile accepted';
  exception when check_violation then null;
  end;

  -- 3f: Stacked on non-stackable
  begin
    perform public.confirm_load_allocation(null, 'f2000000-0000-4000-8000-000000000001', 'test', 1,
      jsonb_build_array(
        jsonb_build_object('placement_id','p1','cargo_id','c2000000-0000-4000-8000-000000000003','cargo_unit_index',1,
          'position_x_cm',0,'position_y_cm',0,'position_z_cm',0,'placed_width_cm',40,'placed_height_cm',30,'placed_length_cm',60,'orientation','WHL','loading_order',1),
        jsonb_build_object('placement_id','p2','cargo_id','c2000000-0000-4000-8000-000000000002','cargo_unit_index',1,
          'position_x_cm',0,'position_y_cm',30,'position_z_cm',0,'placed_width_cm',30,'placed_height_cm',50,'placed_length_cm',40,'orientation','WHL','loading_order',2)
      ), '[]'::jsonb);
    raise exception 'Stacking on non-stackable accepted';
  exception when check_violation then null;
  end;

  -- 3g: Floating / unsupported overhang
  begin
    perform public.confirm_load_allocation(null, 'f2000000-0000-4000-8000-000000000001', 'test', 1,
      jsonb_build_array(
        jsonb_build_object('placement_id','p1','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',1,
          'position_x_cm',0,'position_y_cm',50,'position_z_cm',0,'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',1)
      ), '[]'::jsonb);
    raise exception 'Floating placement accepted';
  exception when check_violation then null;
  end;

  -- 3h: Loading order violation (supported before supporter)
  begin
    perform public.confirm_load_allocation(null, 'f2000000-0000-4000-8000-000000000001', 'test', 1,
      jsonb_build_array(
        jsonb_build_object('placement_id','p1','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',1,
          'position_x_cm',0,'position_y_cm',0,'position_z_cm',0,'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',2),
        jsonb_build_object('placement_id','p2','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',2,
          'position_x_cm',0,'position_y_cm',50,'position_z_cm',0,'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',1)
      ), '[]'::jsonb);
    raise exception 'Invalid loading order accepted';
  exception when check_violation then null;
  end;
end $$;

-- Test 4: Partial allocation (7 of 10 on Fleet 1 with multi-surface bridge cargo),
-- verify cargo stays pending, guard blocks destructive edit, Fleet 2 takes remaining 3.
do $$
declare
  v_alloc1 uuid;
  v_alloc2 uuid;
  v_items1 jsonb;
  v_items2 jsonb;
begin
  -- 7 units of ALC-01 (70 kg) + 1 bridge unit ALC-04 (12 kg) resting across #1 and #2!
  v_items1 := jsonb_build_array(
    jsonb_build_object('placement_id','u1','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',1,
      'position_x_cm',0,'position_y_cm',0,'position_z_cm',0,'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',1),
    jsonb_build_object('placement_id','u2','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',2,
      'position_x_cm',50,'position_y_cm',0,'position_z_cm',0,'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',2),
    jsonb_build_object('placement_id','u3','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',3,
      'position_x_cm',0,'position_y_cm',0,'position_z_cm',50,'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',3),
    jsonb_build_object('placement_id','u4','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',4,
      'position_x_cm',50,'position_y_cm',0,'position_z_cm',50,'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',4),
    jsonb_build_object('placement_id','u5','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',5,
      'position_x_cm',0,'position_y_cm',0,'position_z_cm',100,'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',5),
    jsonb_build_object('placement_id','u6','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',6,
      'position_x_cm',50,'position_y_cm',0,'position_z_cm',100,'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',6),
    jsonb_build_object('placement_id','u7','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',7,
      'position_x_cm',0,'position_y_cm',0,'position_z_cm',150,'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',7),
    jsonb_build_object('placement_id','bridge','cargo_id','c2000000-0000-4000-8000-000000000004','cargo_unit_index',1,
      'position_x_cm',0,'position_y_cm',50,'position_z_cm',0,'placed_width_cm',100,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',8)
  );
  v_alloc1 := public.confirm_load_allocation(
    null, 'f2000000-0000-4000-8000-000000000001', 'ep-3d-v1.0.0', 22, v_items1, '[]'::jsonb
  );
  assert (select status = 'pending' from public.cargos where id = 'c2000000-0000-4000-8000-000000000001');
  assert (select status = 'allocated' from public.cargos where id = 'c2000000-0000-4000-8000-000000000004');
  assert (select reserved_quantity = 7 from public.cargo_active_reservations() where cargo_id = 'c2000000-0000-4000-8000-000000000001');

  -- Duplicate confirmed allocation on same fleet must fail.
  begin
    perform public.confirm_load_allocation(
      null, 'f2000000-0000-4000-8000-000000000001', 'ep-3d-v1.0.0', 5,
      jsonb_build_array(jsonb_build_object('placement_id','dup','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',8,
        'position_x_cm',0,'position_y_cm',0,'position_z_cm',0,'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',1)),
      '[]'::jsonb);
    raise exception 'Conflicting confirmed allocation on same fleet accepted';
  exception when unique_violation then null;
  end;

  -- Shrinking quantity below reserved or changing physical dims must fail.
  begin
    update public.cargos set quantity = 6 where id = 'c2000000-0000-4000-8000-000000000001';
    raise exception 'Shrinking cargo below reserved qty accepted';
  exception when check_violation then null;
  end;
  begin
    update public.cargos set weight_kg = 20 where id = 'c2000000-0000-4000-8000-000000000001';
    raise exception 'Editing reserved cargo weight accepted';
  exception when check_violation then null;
  end;
  begin
    delete from public.cargos where id = 'c2000000-0000-4000-8000-000000000001';
    raise exception 'Deleting reserved cargo accepted';
  exception when check_violation then null;
  end;
  -- Updating destination on partially reserved pending cargo is allowed.
  update public.cargos set destination = 'Bandung Barat' where id = 'c2000000-0000-4000-8000-000000000001';

  -- Over-reserving on Fleet 2 (4 units when only 3 remain) must fail.
  begin
    perform public.confirm_load_allocation(
      null, 'f2000000-0000-4000-8000-000000000002', 'ep-3d-v1.0.0', 5,
      jsonb_build_array(
        jsonb_build_object('placement_id','o1','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',1,'position_x_cm',0,'position_y_cm',0,'position_z_cm',0,'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',1),
        jsonb_build_object('placement_id','o2','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',2,'position_x_cm',50,'position_y_cm',0,'position_z_cm',0,'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',2),
        jsonb_build_object('placement_id','o3','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',3,'position_x_cm',0,'position_y_cm',0,'position_z_cm',50,'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',3),
        jsonb_build_object('placement_id','o4','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',4,'position_x_cm',50,'position_y_cm',0,'position_z_cm',50,'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',4)
      ), '[]'::jsonb);
    raise exception 'Over-reservation accepted';
  exception when check_violation then null;
  end;

  -- Warehouse staff confirms exact remaining 3 units on Fleet 2 -> ALC-01 becomes 'allocated'.
  perform set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000002', true);
  v_items2 := jsonb_build_array(
    jsonb_build_object('placement_id','r1','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',1,'position_x_cm',0,'position_y_cm',0,'position_z_cm',0,'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',1),
    jsonb_build_object('placement_id','r2','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',2,'position_x_cm',50,'position_y_cm',0,'position_z_cm',0,'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',2),
    jsonb_build_object('placement_id','r3','cargo_id','c2000000-0000-4000-8000-000000000001','cargo_unit_index',3,'position_x_cm',0,'position_y_cm',0,'position_z_cm',50,'placed_width_cm',50,'placed_height_cm',50,'placed_length_cm',50,'orientation','WHL','loading_order',3)
  );
  v_alloc2 := public.confirm_load_allocation(
    null, 'f2000000-0000-4000-8000-000000000002', 'ep-3d-v1.0.0', 9, v_items2, '[]'::jsonb
  );
  assert (select status = 'allocated' from public.cargos where id = 'c2000000-0000-4000-8000-000000000001');

  -- Driver 1 sees ONLY Fleet 1 confirmed allocation & items, NOT drafts or Fleet 2.
  perform set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000003', true);
  assert (select count(*) = 1 from public.load_allocations);
  assert (select fleet_id = 'f2000000-0000-4000-8000-000000000001' from public.load_allocations);
  assert (select count(*) = 8 from public.load_allocation_items);
  assert (select count(*) = 0 from public.cargo_reservations);
  assert (select count(*) = 0 from public.load_allocation_unallocated);

  -- Driver 1 cannot call mutating RPCs.
  begin
    perform public.cancel_load_allocation(v_alloc1);
    raise exception 'Driver cancelled allocation';
  exception when insufficient_privilege then null;
  end;

  -- Cancel Fleet 2 allocation as warehouse staff -> ALC-01 reverts to 'pending' with 7 reserved.
  perform set_config('request.jwt.claim.sub', 'a1000000-0000-4000-8000-000000000002', true);
  perform public.cancel_load_allocation(v_alloc2);
  assert (select status = 'cancelled' from public.load_allocations where id = v_alloc2);
  assert (select status = 'pending' from public.cargos where id = 'c2000000-0000-4000-8000-000000000001');
  assert (select reserved_quantity = 7 from public.cargo_active_reservations() where cargo_id = 'c2000000-0000-4000-8000-000000000001');
end $$;

-- Test 5: Anonymous access blocked.
reset role;
set local role anon;
do $$
begin
  begin
    perform 1 from public.load_allocations;
    raise exception 'Anonymous read accepted';
  exception when insufficient_privilege then null;
  end;
end $$;

rollback;
