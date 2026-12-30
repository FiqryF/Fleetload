begin;

create sequence fleetload_private.load_allocation_code_seq start 1;
revoke all on sequence fleetload_private.load_allocation_code_seq from public, anon, authenticated;

create table public.load_allocations (
  id uuid primary key default gen_random_uuid(),
  allocation_code text not null default ('AL-' || lpad(nextval('fleetload_private.load_allocation_code_seq')::text, 5, '0')),
  fleet_id uuid not null references public.fleets(id) on delete restrict,
  status text not null default 'draft' check (status in ('draft','confirmed','cancelled')),
  algorithm_version text not null check (char_length(btrim(algorithm_version)) between 1 and 40),
  fleet_dimension_snapshot jsonb not null,
  max_payload_snapshot_kg numeric(10,2) not null check (max_payload_snapshot_kg > 0),
  selected_quantity integer not null check (selected_quantity >= 0),
  allocated_quantity integer not null check (allocated_quantity >= 0),
  unallocated_quantity integer not null check (unallocated_quantity >= 0),
  allocated_weight_kg numeric(12,2) not null check (allocated_weight_kg >= 0),
  allocated_volume_m3 numeric(12,4) not null check (allocated_volume_m3 >= 0),
  volume_utilization_percent numeric(6,2) not null check (volume_utilization_percent between 0 and 100),
  weight_utilization_percent numeric(6,2) not null check (weight_utilization_percent between 0 and 100),
  execution_time_ms integer not null default 0 check (execution_time_ms >= 0),
  created_by uuid not null default auth.uid() references public.profiles(id) on delete restrict,
  confirmed_by uuid references public.profiles(id) on delete restrict,
  confirmed_at timestamptz,
  cancelled_by uuid references public.profiles(id) on delete restrict,
  cancelled_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint load_allocations_code_key unique (allocation_code),
  constraint load_allocations_qty_sum check (allocated_quantity + unallocated_quantity = selected_quantity),
  constraint load_allocations_confirm_meta check (
    (status = 'confirmed' and confirmed_at is not null and confirmed_by is not null and allocated_quantity > 0)
    or status <> 'confirmed'
  ),
  constraint load_allocations_cancel_meta check (
    (status = 'cancelled' and cancelled_at is not null and cancelled_by is not null)
    or status <> 'cancelled'
  )
);

-- Prevent conflicting active confirmed allocations on the same fleet.
create unique index load_allocations_one_confirmed_per_fleet
  on public.load_allocations (fleet_id)
  where status = 'confirmed';
create index load_allocations_fleet_status_idx on public.load_allocations (fleet_id, status);
create index load_allocations_created_at_idx on public.load_allocations (created_at desc);

create table public.load_allocation_items (
  id uuid primary key default gen_random_uuid(),
  allocation_id uuid not null references public.load_allocations(id) on delete cascade,
  placement_id text not null check (char_length(btrim(placement_id)) between 1 and 80),
  cargo_id uuid not null references public.cargos(id) on delete restrict,
  cargo_unit_index integer not null check (cargo_unit_index >= 1),
  cargo_snapshot jsonb not null,
  position_x_cm integer not null check (position_x_cm >= 0),
  position_y_cm integer not null check (position_y_cm >= 0),
  position_z_cm integer not null check (position_z_cm >= 0),
  placed_width_cm integer not null check (placed_width_cm > 0),
  placed_height_cm integer not null check (placed_height_cm > 0),
  placed_length_cm integer not null check (placed_length_cm > 0),
  orientation text not null check (orientation in ('WHL','LHW','HWL','HLW','WLH','LWH')),
  weight_kg numeric(10,2) not null check (weight_kg > 0),
  is_fragile boolean not null,
  is_stackable boolean not null,
  loading_order integer not null check (loading_order >= 1),
  constraint load_allocation_items_placement_key unique (allocation_id, placement_id),
  constraint load_allocation_items_unit_key unique (allocation_id, cargo_id, cargo_unit_index),
  constraint load_allocation_items_order_key unique (allocation_id, loading_order)
);
create index load_allocation_items_cargo_idx on public.load_allocation_items (cargo_id);
create index load_allocation_items_alloc_order_idx on public.load_allocation_items (allocation_id, loading_order);

create table public.load_allocation_unallocated (
  id uuid primary key default gen_random_uuid(),
  allocation_id uuid not null references public.load_allocations(id) on delete cascade,
  cargo_id uuid not null references public.cargos(id) on delete restrict,
  cargo_unit_index integer not null check (cargo_unit_index >= 1),
  cargo_snapshot jsonb not null,
  reason_code text not null check (reason_code in (
    'INVALID_DIMENSIONS','INVALID_WEIGHT','CARGO_TOO_LARGE','PAYLOAD_LIMIT',
    'INSUFFICIENT_SPACE','NO_VALID_ORIENTATION','STACKING_RESTRICTION',
    'SUPPORT_RESTRICTION','NO_FEASIBLE_PLACEMENT'
  )),
  reason_message text not null check (char_length(btrim(reason_message)) between 1 and 300),
  constraint load_allocation_unallocated_unit_key unique (allocation_id, cargo_id, cargo_unit_index)
);
create index load_allocation_unallocated_alloc_idx on public.load_allocation_unallocated (allocation_id);

create table public.cargo_reservations (
  id uuid primary key default gen_random_uuid(),
  allocation_id uuid not null references public.load_allocations(id) on delete cascade,
  cargo_id uuid not null references public.cargos(id) on delete restrict,
  reserved_quantity integer not null check (reserved_quantity > 0),
  status text not null default 'active' check (status in ('active','released')),
  created_at timestamptz not null default now(),
  released_at timestamptz,
  constraint cargo_reservations_alloc_cargo_key unique (allocation_id, cargo_id),
  constraint cargo_reservations_release_meta check (
    (status = 'released' and released_at is not null) or status = 'active'
  )
);
create index cargo_reservations_cargo_active_idx
  on public.cargo_reservations (cargo_id)
  where status = 'active';

create trigger load_allocations_timestamp
  before update on public.load_allocations
  for each row execute function public.set_profile_updated_at();

-- Guard cargos against destructive edits/deletes while actively reserved.
create function fleetload_private.guard_cargo_reservations()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  v_reserved integer;
begin
  select coalesce(sum(r.reserved_quantity), 0)::integer
    into v_reserved
  from public.cargo_reservations r
  where r.cargo_id = old.id and r.status = 'active';

  if v_reserved > 0 then
    if tg_op = 'DELETE' then
      raise exception 'Cargo has % active reserved unit(s) and cannot be deleted', v_reserved
        using errcode = '23514';
    end if;
    if new.quantity < v_reserved then
      raise exception 'Cargo quantity (%) cannot be lower than reserved quantity (%)', new.quantity, v_reserved
        using errcode = '23514';
    end if;
    if new.length_cm is distinct from old.length_cm
       or new.width_cm is distinct from old.width_cm
       or new.height_cm is distinct from old.height_cm
       or new.weight_kg is distinct from old.weight_kg
       or new.is_fragile is distinct from old.is_fragile
       or new.is_stackable is distinct from old.is_stackable
       or new.allow_rotation is distinct from old.allow_rotation then
      raise exception 'Cannot modify physical dimensions or handling flags of reserved cargo'
        using errcode = '23514';
    end if;
  end if;

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$$;
revoke all on function fleetload_private.guard_cargo_reservations() from public;

create trigger cargos_guard_reservations
  before update or delete on public.cargos
  for each row execute function fleetload_private.guard_cargo_reservations();

-- RLS: direct table mutations revoked; all writes go through validated RPCs.
alter table public.load_allocations enable row level security;
alter table public.load_allocation_items enable row level security;
alter table public.load_allocation_unallocated enable row level security;
alter table public.cargo_reservations enable row level security;

revoke all on public.load_allocations, public.load_allocation_items,
  public.load_allocation_unallocated, public.cargo_reservations
  from public, anon, authenticated;

grant select on public.load_allocations, public.load_allocation_items,
  public.load_allocation_unallocated, public.cargo_reservations
  to authenticated;

create policy load_allocations_read on public.load_allocations
  for select to authenticated using (
    (select fleetload_private.active_role()) in ('admin','warehouse_staff')
    or (
      (select fleetload_private.active_role()) = 'driver'
      and status = 'confirmed'
      and exists (
        select 1 from public.fleets f
        where f.id = fleet_id
          and f.is_active
          and f.assigned_driver_id = (select auth.uid())
      )
    )
  );

create policy load_allocation_items_read on public.load_allocation_items
  for select to authenticated using (
    (select fleetload_private.active_role()) in ('admin','warehouse_staff')
    or (
      (select fleetload_private.active_role()) = 'driver'
      and exists (
        select 1 from public.load_allocations a
        join public.fleets f on f.id = a.fleet_id
        where a.id = allocation_id
          and a.status = 'confirmed'
          and f.is_active
          and f.assigned_driver_id = (select auth.uid())
      )
    )
  );

create policy load_allocation_unallocated_read on public.load_allocation_unallocated
  for select to authenticated using (
    (select fleetload_private.active_role()) in ('admin','warehouse_staff')
  );

create policy cargo_reservations_read on public.cargo_reservations
  for select to authenticated using (
    (select fleetload_private.active_role()) in ('admin','warehouse_staff')
  );

-- Helper: return caller role or raise insufficient_privilege.
create function fleetload_private.require_planner_role()
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_role public.fleetload_role;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  select p.role into v_role
  from public.profiles p
  where p.id = v_uid and p.is_active;
  if v_role is null or v_role not in ('admin','warehouse_staff') then
    raise exception 'Only active admin or warehouse staff can manage allocations'
      using errcode = '42501';
  end if;
  return v_uid;
end;
$$;
revoke all on function fleetload_private.require_planner_role() from public;

-- Helper: apply orientation to integer cm cargo dimensions.
create function fleetload_private.oriented_dims(
  p_w integer,
  p_h integer,
  p_l integer,
  p_orientation text
) returns table (out_w integer, out_h integer, out_l integer)
language sql immutable set search_path = ''
as $$
  select case p_orientation
    when 'WHL' then p_w
    when 'LHW' then p_l
    when 'HWL' then p_h
    when 'HLW' then p_h
    when 'WLH' then p_w
    when 'LWH' then p_l
  end,
  case p_orientation
    when 'WHL' then p_h
    when 'LHW' then p_h
    when 'HWL' then p_w
    when 'HLW' then p_l
    when 'WLH' then p_l
    when 'LWH' then p_w
  end,
  case p_orientation
    when 'WHL' then p_l
    when 'LHW' then p_w
    when 'HWL' then p_l
    when 'HLW' then p_w
    when 'WLH' then p_h
    when 'LWH' then p_h
  end;
$$;
revoke all on function fleetload_private.oriented_dims(integer,integer,integer,text) from public;

-- Helper: build cargo snapshot JSON from authoritative DB row.
create function fleetload_private.cargo_snapshot_json(p_cargo public.cargos)
returns jsonb language sql immutable set search_path = ''
as $$
  select jsonb_build_object(
    'cargo_id', p_cargo.id,
    'cargo_code', p_cargo.cargo_code,
    'cargo_name', p_cargo.cargo_name,
    'category', p_cargo.category,
    'destination', p_cargo.destination,
    'length_cm', p_cargo.length_cm,
    'width_cm', p_cargo.width_cm,
    'height_cm', p_cargo.height_cm,
    'weight_kg', p_cargo.weight_kg,
    'is_fragile', p_cargo.is_fragile,
    'is_stackable', p_cargo.is_stackable,
    'allow_rotation', p_cargo.allow_rotation
  );
$$;
revoke all on function fleetload_private.cargo_snapshot_json(public.cargos) from public;

-- RPC 1: Save or recalculate a draft allocation (does NOT reserve cargo).
create function public.save_load_allocation_draft(
  p_allocation_id uuid,
  p_fleet_id uuid,
  p_algorithm_version text,
  p_execution_time_ms integer,
  p_items jsonb,
  p_unallocated jsonb default '[]'::jsonb
) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid;
  v_fleet public.fleets%rowtype;
  v_existing public.load_allocations%rowtype;
  v_alloc_id uuid;
  v_comp_w integer;
  v_comp_h integer;
  v_comp_l integer;
  v_comp_vol numeric;
  v_alloc_qty integer := 0;
  v_unalloc_qty integer := 0;
  v_alloc_weight numeric(12,2) := 0;
  v_alloc_vol_cm3 numeric := 0;
  v_vol_util numeric(6,2) := 0;
  v_wt_util numeric(6,2) := 0;
  v_item jsonb;
  v_unalloc jsonb;
  v_cargo public.cargos%rowtype;
begin
  v_uid := fleetload_private.require_planner_role();

  if p_items is null or jsonb_typeof(p_items) <> 'array' then
    raise exception 'p_items must be a JSON array' using errcode = '22023';
  end if;
  if p_unallocated is null or jsonb_typeof(p_unallocated) <> 'array' then
    raise exception 'p_unallocated must be a JSON array' using errcode = '22023';
  end if;
  if jsonb_array_length(p_items) + jsonb_array_length(p_unallocated) > 500 then
    raise exception 'Allocation exceeds maximum of 500 units' using errcode = '22023';
  end if;

  select * into v_fleet from public.fleets where id = p_fleet_id and is_active;
  if not found then
    raise exception 'Fleet not found or inactive' using errcode = '23514';
  end if;

  v_comp_w := floor(v_fleet.cargo_width_cm)::integer;
  v_comp_h := floor(v_fleet.cargo_height_cm)::integer;
  v_comp_l := floor(v_fleet.cargo_length_cm)::integer;
  v_comp_vol := v_comp_w::numeric * v_comp_h::numeric * v_comp_l::numeric;

  if p_allocation_id is not null then
    select * into v_existing from public.load_allocations where id = p_allocation_id for update;
    if not found then
      raise exception 'Draft allocation not found' using errcode = '23514';
    end if;
    if v_existing.status <> 'draft' then
      raise exception 'Only draft allocations can be updated' using errcode = '23514';
    end if;
    v_alloc_id := v_existing.id;
  else
    insert into public.load_allocations (
      fleet_id, status, algorithm_version, fleet_dimension_snapshot, max_payload_snapshot_kg,
      selected_quantity, allocated_quantity, unallocated_quantity,
      allocated_weight_kg, allocated_volume_m3,
      volume_utilization_percent, weight_utilization_percent,
      execution_time_ms, created_by
    ) values (
      v_fleet.id, 'draft', p_algorithm_version,
      jsonb_build_object(
        'fleet_id', v_fleet.id,
        'fleet_code', v_fleet.fleet_code,
        'vehicle_name', v_fleet.vehicle_name,
        'vehicle_type', v_fleet.vehicle_type,
        'license_plate', v_fleet.license_plate,
        'assigned_driver_id', v_fleet.assigned_driver_id,
        'cargo_length_cm', v_fleet.cargo_length_cm,
        'cargo_width_cm', v_fleet.cargo_width_cm,
        'cargo_height_cm', v_fleet.cargo_height_cm,
        'packed_width_cm', v_comp_w,
        'packed_height_cm', v_comp_h,
        'packed_length_cm', v_comp_l,
        'max_payload_kg', v_fleet.max_payload_kg
      ),
      v_fleet.max_payload_kg,
      0, 0, 0, 0, 0, 0, 0, greatest(coalesce(p_execution_time_ms, 0), 0), v_uid
    ) returning id into v_alloc_id;
  end if;

  delete from public.load_allocation_items where allocation_id = v_alloc_id;
  delete from public.load_allocation_unallocated where allocation_id = v_alloc_id;

  for v_item in select value from jsonb_array_elements(p_items) loop
    select * into v_cargo from public.cargos where id = (v_item->>'cargo_id')::uuid;
    if not found then
      raise exception 'Referenced cargo not found' using errcode = '23503';
    end if;
    insert into public.load_allocation_items (
      allocation_id, placement_id, cargo_id, cargo_unit_index, cargo_snapshot,
      position_x_cm, position_y_cm, position_z_cm,
      placed_width_cm, placed_height_cm, placed_length_cm,
      orientation, weight_kg, is_fragile, is_stackable, loading_order
    ) values (
      v_alloc_id,
      v_item->>'placement_id',
      v_cargo.id,
      (v_item->>'cargo_unit_index')::integer,
      fleetload_private.cargo_snapshot_json(v_cargo),
      (v_item->>'position_x_cm')::integer,
      (v_item->>'position_y_cm')::integer,
      (v_item->>'position_z_cm')::integer,
      (v_item->>'placed_width_cm')::integer,
      (v_item->>'placed_height_cm')::integer,
      (v_item->>'placed_length_cm')::integer,
      v_item->>'orientation',
      v_cargo.weight_kg,
      v_cargo.is_fragile,
      v_cargo.is_stackable,
      (v_item->>'loading_order')::integer
    );
    v_alloc_qty := v_alloc_qty + 1;
    v_alloc_weight := v_alloc_weight + v_cargo.weight_kg;
    v_alloc_vol_cm3 := v_alloc_vol_cm3 + (
      (v_item->>'placed_width_cm')::numeric *
      (v_item->>'placed_height_cm')::numeric *
      (v_item->>'placed_length_cm')::numeric
    );
  end loop;

  for v_unalloc in select value from jsonb_array_elements(p_unallocated) loop
    select * into v_cargo from public.cargos where id = (v_unalloc->>'cargo_id')::uuid;
    if not found then
      raise exception 'Referenced unallocated cargo not found' using errcode = '23503';
    end if;
    insert into public.load_allocation_unallocated (
      allocation_id, cargo_id, cargo_unit_index, cargo_snapshot, reason_code, reason_message
    ) values (
      v_alloc_id,
      v_cargo.id,
      (v_unalloc->>'cargo_unit_index')::integer,
      fleetload_private.cargo_snapshot_json(v_cargo),
      v_unalloc->>'reason_code',
      v_unalloc->>'reason_message'
    );
    v_unalloc_qty := v_unalloc_qty + 1;
  end loop;

  if v_comp_vol > 0 then
    v_vol_util := round(least((v_alloc_vol_cm3 / v_comp_vol) * 100, 100), 2);
  end if;
  if v_fleet.max_payload_kg > 0 then
    v_wt_util := round(least((v_alloc_weight / v_fleet.max_payload_kg) * 100, 100), 2);
  end if;

  update public.load_allocations set
    fleet_id = v_fleet.id,
    algorithm_version = p_algorithm_version,
    fleet_dimension_snapshot = jsonb_build_object(
      'fleet_id', v_fleet.id,
      'fleet_code', v_fleet.fleet_code,
      'vehicle_name', v_fleet.vehicle_name,
      'vehicle_type', v_fleet.vehicle_type,
      'license_plate', v_fleet.license_plate,
      'assigned_driver_id', v_fleet.assigned_driver_id,
      'cargo_length_cm', v_fleet.cargo_length_cm,
      'cargo_width_cm', v_fleet.cargo_width_cm,
      'cargo_height_cm', v_fleet.cargo_height_cm,
      'packed_width_cm', v_comp_w,
      'packed_height_cm', v_comp_h,
      'packed_length_cm', v_comp_l,
      'max_payload_kg', v_fleet.max_payload_kg
    ),
    max_payload_snapshot_kg = v_fleet.max_payload_kg,
    selected_quantity = v_alloc_qty + v_unalloc_qty,
    allocated_quantity = v_alloc_qty,
    unallocated_quantity = v_unalloc_qty,
    allocated_weight_kg = v_alloc_weight,
    allocated_volume_m3 = round(v_alloc_vol_cm3 / 1000000.0, 4),
    volume_utilization_percent = v_vol_util,
    weight_utilization_percent = v_wt_util,
    execution_time_ms = greatest(coalesce(p_execution_time_ms, 0), 0)
  where id = v_alloc_id;

  return v_alloc_id;
end;
$$;
revoke all on function public.save_load_allocation_draft(uuid,uuid,text,integer,jsonb,jsonb) from public, anon;
grant execute on function public.save_load_allocation_draft(uuid,uuid,text,integer,jsonb,jsonb) to authenticated;

-- RPC 2: Transactional confirmation with full independent server-side validation.
create function public.confirm_load_allocation(
  p_allocation_id uuid,
  p_fleet_id uuid,
  p_algorithm_version text,
  p_execution_time_ms integer,
  p_items jsonb,
  p_unallocated jsonb default '[]'::jsonb
) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid;
  v_fleet public.fleets%rowtype;
  v_existing public.load_allocations%rowtype;
  v_alloc_id uuid;
  v_comp_w integer;
  v_comp_h integer;
  v_comp_l integer;
  v_comp_vol numeric;
  v_item_count integer;
  v_alloc_weight numeric(12,2) := 0;
  v_alloc_vol_cm3 numeric := 0;
  v_unalloc_qty integer := 0;
  v_distinct_orders integer;
  v_min_order integer;
  v_max_order integer;
  v_cargo_rec record;
  v_active_reserved integer;
  v_collision_exists boolean;
  v_support_violation boolean;
  v_order_violation boolean;
  v_unalloc jsonb;
  v_cargo public.cargos%rowtype;
  v_check record;
  v_supported_area bigint;
  v_required_area bigint;
  v_expected_w integer;
  v_expected_h integer;
  v_expected_l integer;
begin
  v_uid := fleetload_private.require_planner_role();

  if p_items is null or jsonb_typeof(p_items) <> 'array' then
    raise exception 'p_items must be a JSON array' using errcode = '22023';
  end if;
  if p_unallocated is null or jsonb_typeof(p_unallocated) <> 'array' then
    raise exception 'p_unallocated must be a JSON array' using errcode = '22023';
  end if;
  v_item_count := jsonb_array_length(p_items);
  if v_item_count < 1 or v_item_count > 500 then
    raise exception 'Confirmed allocation must have between 1 and 500 allocated units'
      using errcode = '23514';
  end if;
  if v_item_count + jsonb_array_length(p_unallocated) > 500 then
    raise exception 'Total allocation units exceed maximum of 500' using errcode = '23514';
  end if;

  if p_allocation_id is not null then
    select * into v_existing from public.load_allocations where id = p_allocation_id for update;
    if not found then
      raise exception 'Allocation not found' using errcode = '23514';
    end if;
    if v_existing.status <> 'draft' then
      raise exception 'Only draft allocations can be confirmed' using errcode = '23514';
    end if;
    v_alloc_id := v_existing.id;
  end if;

  -- Lock target fleet row.
  select * into v_fleet from public.fleets where id = p_fleet_id for update;
  if not found or not v_fleet.is_active then
    raise exception 'Fleet not found or inactive' using errcode = '23514';
  end if;
  if v_fleet.status <> 'available' then
    raise exception 'Fleet is not currently available (status=%)', v_fleet.status
      using errcode = '23514';
  end if;
  if exists (
    select 1 from public.load_allocations a
    where a.fleet_id = v_fleet.id and a.status = 'confirmed'
  ) then
    raise exception 'Fleet already has an active confirmed allocation'
      using errcode = '23505';
  end if;

  v_comp_w := floor(v_fleet.cargo_width_cm)::integer;
  v_comp_h := floor(v_fleet.cargo_height_cm)::integer;
  v_comp_l := floor(v_fleet.cargo_length_cm)::integer;
  v_comp_vol := v_comp_w::numeric * v_comp_h::numeric * v_comp_l::numeric;
  if v_comp_w <= 0 or v_comp_h <= 0 or v_comp_l <= 0 then
    raise exception 'Invalid fleet compartment dimensions' using errcode = '23514';
  end if;

  -- Lock all distinct referenced cargo rows in deterministic ID order.
  for v_cargo_rec in
    select distinct (elem->>'cargo_id')::uuid as cargo_id
    from jsonb_array_elements(p_items) as elem
    order by 1
  loop
    select * into v_cargo from public.cargos where id = v_cargo_rec.cargo_id for update;
    if not found then
      raise exception 'Referenced cargo % not found', v_cargo_rec.cargo_id
        using errcode = '23503';
    end if;
    if v_cargo.status <> 'pending' then
      raise exception 'Cargo % is not pending (status=%)', v_cargo.cargo_code, v_cargo.status
        using errcode = '23514';
    end if;
  end loop;

  -- Stage submitted placements using authoritative DB cargo attributes.
  create temp table if not exists _fl_stage_items (
    placement_id text not null,
    cargo_id uuid not null,
    cargo_unit_index integer not null,
    x integer not null,
    y integer not null,
    z integer not null,
    w integer not null,
    h integer not null,
    l integer not null,
    orientation text not null,
    loading_order integer not null,
    weight_kg numeric(10,2) not null,
    is_fragile boolean not null,
    is_stackable boolean not null,
    allow_rotation boolean not null,
    cargo_w integer not null,
    cargo_h integer not null,
    cargo_l integer not null
  ) on commit drop;
  truncate table _fl_stage_items;

  insert into _fl_stage_items (
    placement_id, cargo_id, cargo_unit_index, x, y, z, w, h, l,
    orientation, loading_order, weight_kg, is_fragile, is_stackable,
    allow_rotation, cargo_w, cargo_h, cargo_l
  )
  select
    e->>'placement_id',
    c.id,
    (e->>'cargo_unit_index')::integer,
    (e->>'position_x_cm')::integer,
    (e->>'position_y_cm')::integer,
    (e->>'position_z_cm')::integer,
    (e->>'placed_width_cm')::integer,
    (e->>'placed_height_cm')::integer,
    (e->>'placed_length_cm')::integer,
    e->>'orientation',
    (e->>'loading_order')::integer,
    c.weight_kg,
    c.is_fragile,
    c.is_stackable,
    c.allow_rotation,
    ceil(c.width_cm)::integer,
    ceil(c.height_cm)::integer,
    ceil(c.length_cm)::integer
  from jsonb_array_elements(p_items) as e
  join public.cargos c on c.id = (e->>'cargo_id')::uuid;

  -- Check uniqueness of placement_id, (cargo_id, unit_index), and contiguous loading_order.
  if (select count(distinct placement_id) from _fl_stage_items) <> v_item_count then
    raise exception 'Duplicate placement_id detected' using errcode = '23514';
  end if;
  if (select count(*) from (select distinct cargo_id, cargo_unit_index from _fl_stage_items) d) <> v_item_count then
    raise exception 'Duplicate cargo unit detected' using errcode = '23514';
  end if;
  select count(distinct loading_order), min(loading_order), max(loading_order)
    into v_distinct_orders, v_min_order, v_max_order
  from _fl_stage_items;
  if v_distinct_orders <> v_item_count or v_min_order <> 1 or v_max_order <> v_item_count then
    raise exception 'loading_order must be contiguous 1..%', v_item_count using errcode = '23514';
  end if;

  -- Check available cargo quantity accounting for existing active reservations.
  for v_cargo_rec in
    select s.cargo_id, count(*)::integer as submitted_qty, c.quantity as total_qty, c.cargo_code
    from _fl_stage_items s
    join public.cargos c on c.id = s.cargo_id
    group by s.cargo_id, c.quantity, c.cargo_code
  loop
    select coalesce(sum(r.reserved_quantity), 0)::integer
      into v_active_reserved
    from public.cargo_reservations r
    where r.cargo_id = v_cargo_rec.cargo_id
      and r.status = 'active';
    if v_active_reserved + v_cargo_rec.submitted_qty > v_cargo_rec.total_qty then
      raise exception 'Insufficient available quantity for cargo % (requested %, reserved %, total %)',
        v_cargo_rec.cargo_code, v_cargo_rec.submitted_qty, v_active_reserved, v_cargo_rec.total_qty
        using errcode = '23514';
    end if;
  end loop;

  -- Validate bounds, orientation rules, and accumulate authoritative weight/volume.
  for v_check in select * from _fl_stage_items loop
    if v_check.orientation not in ('WHL','LHW','HWL','HLW','WLH','LWH') then
      raise exception 'Invalid orientation % for %', v_check.orientation, v_check.placement_id
        using errcode = '23514';
    end if;
    if not v_check.allow_rotation and v_check.orientation <> 'WHL' then
      raise exception 'Cargo % does not allow rotation', v_check.placement_id
        using errcode = '23514';
    end if;
    if v_check.is_fragile and v_check.orientation not in ('WHL','LHW') then
      raise exception 'Fragile cargo % must remain upright', v_check.placement_id
        using errcode = '23514';
    end if;

    select out_w, out_h, out_l into v_expected_w, v_expected_h, v_expected_l
    from fleetload_private.oriented_dims(
      v_check.cargo_w, v_check.cargo_h, v_check.cargo_l, v_check.orientation
    );
    if v_check.w <> v_expected_w or v_check.h <> v_expected_h or v_check.l <> v_expected_l then
      raise exception 'Submitted dimensions do not match DB cargo dimensions for %', v_check.placement_id
        using errcode = '23514';
    end if;

    if v_check.x < 0 or v_check.y < 0 or v_check.z < 0
       or v_check.x + v_check.w > v_comp_w
       or v_check.y + v_check.h > v_comp_h
       or v_check.z + v_check.l > v_comp_l then
      raise exception 'Placement % exceeds compartment bounds', v_check.placement_id
        using errcode = '23514';
    end if;

    v_alloc_weight := v_alloc_weight + v_check.weight_kg;
    v_alloc_vol_cm3 := v_alloc_vol_cm3 + (v_check.w::numeric * v_check.h::numeric * v_check.l::numeric);
  end loop;

  if v_alloc_weight > v_fleet.max_payload_kg then
    raise exception 'Total weight % kg exceeds fleet max payload % kg',
      v_alloc_weight, v_fleet.max_payload_kg
      using errcode = '23514';
  end if;

  -- Pairwise 3D AABB collision check (strict intersection; face contact allowed).
  select exists (
    select 1
    from _fl_stage_items a
    join _fl_stage_items b on a.placement_id < b.placement_id
    where least(a.x + a.w, b.x + b.w) - greatest(a.x, b.x) > 0
      and least(a.y + a.h, b.y + b.h) - greatest(a.y, b.y) > 0
      and least(a.z + a.l, b.z + b.l) - greatest(a.z, b.z) > 0
  ) into v_collision_exists;
  if v_collision_exists then
    raise exception '3D bounding box collision detected in submitted placements'
      using errcode = '23514';
  end if;

  -- Support, fragile/non-stackable prohibition, and topological loading_order check.
  for v_check in select * from _fl_stage_items where y > 0 loop
    select
      coalesce(sum(
        (least(v_check.x + v_check.w, sup.x + sup.w) - greatest(v_check.x, sup.x))::bigint *
        (least(v_check.z + v_check.l, sup.z + sup.l) - greatest(v_check.z, sup.z))::bigint
      ), 0),
      coalesce(bool_or(sup.is_fragile or not sup.is_stackable), false),
      coalesce(bool_or(sup.loading_order >= v_check.loading_order), false)
    into v_supported_area, v_support_violation, v_order_violation
    from _fl_stage_items sup
    where sup.placement_id <> v_check.placement_id
      and sup.y + sup.h = v_check.y
      and least(v_check.x + v_check.w, sup.x + sup.w) - greatest(v_check.x, sup.x) > 0
      and least(v_check.z + v_check.l, sup.z + sup.l) - greatest(v_check.z, sup.z) > 0;

    v_required_area := v_check.w::bigint * v_check.l::bigint;
    if v_support_violation then
      raise exception 'Placement % rests on fragile or non-stackable cargo', v_check.placement_id
        using errcode = '23514';
    end if;
    if v_supported_area <> v_required_area then
      raise exception 'Placement % lacks full-footprint support (%/%)',
        v_check.placement_id, v_supported_area, v_required_area
        using errcode = '23514';
    end if;
    if v_order_violation then
      raise exception 'Support dependency loading_order violation on %', v_check.placement_id
        using errcode = '23514';
    end if;
  end loop;

  -- Persist confirmed allocation atomically.
  v_unalloc_qty := jsonb_array_length(p_unallocated);
  if v_alloc_id is null then
    insert into public.load_allocations (
      fleet_id, status, algorithm_version, fleet_dimension_snapshot, max_payload_snapshot_kg,
      selected_quantity, allocated_quantity, unallocated_quantity,
      allocated_weight_kg, allocated_volume_m3,
      volume_utilization_percent, weight_utilization_percent,
      execution_time_ms, created_by, confirmed_by, confirmed_at
    ) values (
      v_fleet.id, 'confirmed', p_algorithm_version,
      jsonb_build_object(
        'fleet_id', v_fleet.id,
        'fleet_code', v_fleet.fleet_code,
        'vehicle_name', v_fleet.vehicle_name,
        'vehicle_type', v_fleet.vehicle_type,
        'license_plate', v_fleet.license_plate,
        'assigned_driver_id', v_fleet.assigned_driver_id,
        'cargo_length_cm', v_fleet.cargo_length_cm,
        'cargo_width_cm', v_fleet.cargo_width_cm,
        'cargo_height_cm', v_fleet.cargo_height_cm,
        'packed_width_cm', v_comp_w,
        'packed_height_cm', v_comp_h,
        'packed_length_cm', v_comp_l,
        'max_payload_kg', v_fleet.max_payload_kg
      ),
      v_fleet.max_payload_kg,
      v_item_count + v_unalloc_qty, v_item_count, v_unalloc_qty,
      v_alloc_weight,
      round(v_alloc_vol_cm3 / 1000000.0, 4),
      round((v_alloc_vol_cm3 / v_comp_vol) * 100, 2),
      round((v_alloc_weight / v_fleet.max_payload_kg) * 100, 2),
      greatest(coalesce(p_execution_time_ms, 0), 0),
      v_uid, v_uid, now()
    ) returning id into v_alloc_id;
  else
    delete from public.load_allocation_items where allocation_id = v_alloc_id;
    delete from public.load_allocation_unallocated where allocation_id = v_alloc_id;
    update public.load_allocations set
      fleet_id = v_fleet.id,
      status = 'confirmed',
      algorithm_version = p_algorithm_version,
      fleet_dimension_snapshot = jsonb_build_object(
        'fleet_id', v_fleet.id,
        'fleet_code', v_fleet.fleet_code,
        'vehicle_name', v_fleet.vehicle_name,
        'vehicle_type', v_fleet.vehicle_type,
        'license_plate', v_fleet.license_plate,
        'assigned_driver_id', v_fleet.assigned_driver_id,
        'cargo_length_cm', v_fleet.cargo_length_cm,
        'cargo_width_cm', v_fleet.cargo_width_cm,
        'cargo_height_cm', v_fleet.cargo_height_cm,
        'packed_width_cm', v_comp_w,
        'packed_height_cm', v_comp_h,
        'packed_length_cm', v_comp_l,
        'max_payload_kg', v_fleet.max_payload_kg
      ),
      max_payload_snapshot_kg = v_fleet.max_payload_kg,
      selected_quantity = v_item_count + v_unalloc_qty,
      allocated_quantity = v_item_count,
      unallocated_quantity = v_unalloc_qty,
      allocated_weight_kg = v_alloc_weight,
      allocated_volume_m3 = round(v_alloc_vol_cm3 / 1000000.0, 4),
      volume_utilization_percent = round((v_alloc_vol_cm3 / v_comp_vol) * 100, 2),
      weight_utilization_percent = round((v_alloc_weight / v_fleet.max_payload_kg) * 100, 2),
      execution_time_ms = greatest(coalesce(p_execution_time_ms, 0), 0),
      confirmed_by = v_uid,
      confirmed_at = now()
    where id = v_alloc_id;
  end if;

  insert into public.load_allocation_items (
    allocation_id, placement_id, cargo_id, cargo_unit_index, cargo_snapshot,
    position_x_cm, position_y_cm, position_z_cm,
    placed_width_cm, placed_height_cm, placed_length_cm,
    orientation, weight_kg, is_fragile, is_stackable, loading_order
  )
  select
    v_alloc_id, s.placement_id, s.cargo_id, s.cargo_unit_index,
    fleetload_private.cargo_snapshot_json(c),
    s.x, s.y, s.z, s.w, s.h, s.l,
    s.orientation, s.weight_kg, s.is_fragile, s.is_stackable, s.loading_order
  from _fl_stage_items s
  join public.cargos c on c.id = s.cargo_id
  order by s.loading_order;

  for v_unalloc in select value from jsonb_array_elements(p_unallocated) loop
    select * into v_cargo from public.cargos where id = (v_unalloc->>'cargo_id')::uuid;
    if found then
      insert into public.load_allocation_unallocated (
        allocation_id, cargo_id, cargo_unit_index, cargo_snapshot, reason_code, reason_message
      ) values (
        v_alloc_id,
        v_cargo.id,
        (v_unalloc->>'cargo_unit_index')::integer,
        fleetload_private.cargo_snapshot_json(v_cargo),
        v_unalloc->>'reason_code',
        v_unalloc->>'reason_message'
      );
    end if;
  end loop;

  -- Record active cargo reservations and promote fully-reserved cargos to 'allocated'.
  insert into public.cargo_reservations (allocation_id, cargo_id, reserved_quantity, status)
  select v_alloc_id, s.cargo_id, count(*)::integer, 'active'
  from _fl_stage_items s
  group by s.cargo_id;

  update public.cargos c
  set status = 'allocated'
  where c.id in (select distinct cargo_id from _fl_stage_items)
    and c.status = 'pending'
    and (
      select coalesce(sum(r.reserved_quantity), 0)
      from public.cargo_reservations r
      where r.cargo_id = c.id and r.status = 'active'
    ) = c.quantity;

  return v_alloc_id;
end;
$$;
revoke all on function public.confirm_load_allocation(uuid,uuid,text,integer,jsonb,jsonb) from public, anon;
grant execute on function public.confirm_load_allocation(uuid,uuid,text,integer,jsonb,jsonb) to authenticated;

-- RPC 3: Cancel draft or confirmed allocation and release reservations atomically.
create function public.cancel_load_allocation(p_allocation_id uuid)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid;
  v_alloc public.load_allocations%rowtype;
  v_cargo_id uuid;
begin
  v_uid := fleetload_private.require_planner_role();

  select * into v_alloc from public.load_allocations where id = p_allocation_id for update;
  if not found then
    raise exception 'Allocation not found' using errcode = '23514';
  end if;
  if v_alloc.status = 'cancelled' then
    raise exception 'Allocation is already cancelled' using errcode = '23514';
  end if;

  update public.load_allocations set
    status = 'cancelled',
    cancelled_by = v_uid,
    cancelled_at = now()
  where id = v_alloc.id;

  for v_cargo_id in
    select cargo_id from public.cargo_reservations
    where allocation_id = v_alloc.id and status = 'active'
    order by cargo_id
  loop
    perform 1 from public.cargos where id = v_cargo_id for update;
  end loop;

  update public.cargo_reservations set
    status = 'released',
    released_at = now()
  where allocation_id = v_alloc.id and status = 'active';

  update public.cargos c set
    status = 'pending'
  where c.status = 'allocated'
    and c.id in (
      select cargo_id from public.cargo_reservations where allocation_id = v_alloc.id
    )
    and (
      select coalesce(sum(r.reserved_quantity), 0)
      from public.cargo_reservations r
      where r.cargo_id = c.id and r.status = 'active'
    ) < c.quantity;

  return v_alloc.id;
end;
$$;
revoke all on function public.cancel_load_allocation(uuid) from public, anon;
grant execute on function public.cancel_load_allocation(uuid) to authenticated;

-- RPC 4: Active reservation summary for planners to compute available quantity.
create function public.cargo_active_reservations()
returns table (cargo_id uuid, reserved_quantity integer)
language plpgsql stable security definer set search_path = ''
as $$
begin
  perform fleetload_private.require_planner_role();
  return query
    select r.cargo_id, sum(r.reserved_quantity)::integer as reserved_quantity
    from public.cargo_reservations r
    where r.status = 'active'
    group by r.cargo_id;
end;
$$;
revoke all on function public.cargo_active_reservations() from public, anon;
grant execute on function public.cargo_active_reservations() to authenticated;

commit;
