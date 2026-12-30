begin;

-- Phase 2.4 — QR Loading & Unloading (KF-02 / KF-05)
-- Additive extension on load_allocation_items + immutable qr_scan_logs audit table
-- + hardened cancel_load_allocation + validated loading/unloading RPCs.

alter table public.load_allocation_items
  add column qr_code text,
  add column loading_status text not null default 'pending'
    check (loading_status in ('pending','loaded','unloaded')),
  add column loaded_at timestamptz,
  add column loaded_by uuid references public.profiles(id) on delete restrict,
  add column unloaded_at timestamptz,
  add column unloaded_by uuid references public.profiles(id) on delete restrict;

alter table public.load_allocation_items
  add constraint load_allocation_items_loading_meta check (
    (loading_status = 'pending' and loaded_at is null and loaded_by is null and unloaded_at is null and unloaded_by is null)
    or (loading_status = 'loaded' and loaded_at is not null and loaded_by is not null and unloaded_at is null and unloaded_by is null)
    or (loading_status = 'unloaded' and loaded_at is not null and loaded_by is not null and unloaded_at is not null and unloaded_by is not null)
  );

-- Deterministic human-readable QR code format matching Flutter encoder:
-- FLQR:<ALLOC_CODE>:<ORDER_3DIGITS>:<CARGO_CODE>#<UNIT_INDEX>
create function fleetload_private.assign_allocation_item_qr()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  v_alloc_code text;
  v_cargo_code text;
begin
  if new.qr_code is null or btrim(new.qr_code) = '' then
    select a.allocation_code into v_alloc_code
    from public.load_allocations a
    where a.id = new.allocation_id;

    v_cargo_code := upper(coalesce(
      nullif(btrim(new.cargo_snapshot->>'cargo_code'), ''),
      left(new.cargo_id::text, 8)
    ));

    new.qr_code := 'FLQR:' || upper(coalesce(v_alloc_code, left(new.allocation_id::text, 8)))
      || ':' || lpad(new.loading_order::text, 3, '0')
      || ':' || v_cargo_code
      || '#' || new.cargo_unit_index::text;
  else
    new.qr_code := upper(btrim(new.qr_code));
  end if;
  return new;
end;
$$;
revoke all on function fleetload_private.assign_allocation_item_qr() from public;

create trigger load_allocation_items_assign_qr
  before insert on public.load_allocation_items
  for each row execute function fleetload_private.assign_allocation_item_qr();

-- Backfill any pre-existing rows created under Phase 2.3.2.
update public.load_allocation_items i
set qr_code = 'FLQR:' || upper(a.allocation_code)
  || ':' || lpad(i.loading_order::text, 3, '0')
  || ':' || upper(coalesce(nullif(btrim(i.cargo_snapshot->>'cargo_code'), ''), left(i.cargo_id::text, 8)))
  || '#' || i.cargo_unit_index::text
from public.load_allocations a
where a.id = i.allocation_id
  and (i.qr_code is null or btrim(i.qr_code) = '');

alter table public.load_allocation_items
  alter column qr_code set not null;

create unique index load_allocation_items_qr_code_key
  on public.load_allocation_items (upper(qr_code));
create index load_allocation_items_alloc_status_idx
  on public.load_allocation_items (allocation_id, loading_status);

-- Audit log for every QR verification attempt (accepted and rejected).
create table public.qr_scan_logs (
  id uuid primary key default gen_random_uuid(),
  allocation_id uuid not null references public.load_allocations(id) on delete cascade,
  allocation_item_id uuid references public.load_allocation_items(id) on delete set null,
  cargo_id uuid references public.cargos(id) on delete restrict,
  scan_type text not null check (scan_type in ('load','unload')),
  scan_result text not null check (scan_result in ('accepted','rejected')),
  verification_method text not null check (verification_method in ('qr_camera','manual_code')),
  scanned_code text not null check (char_length(btrim(scanned_code)) between 1 and 200),
  rejection_reason text,
  scanned_by uuid not null default auth.uid() references public.profiles(id) on delete restrict,
  scanned_at timestamptz not null default now(),
  notes text not null default '' check (char_length(notes) <= 300)
);

create index qr_scan_logs_alloc_time_idx
  on public.qr_scan_logs (allocation_id, scanned_at desc);
create index qr_scan_logs_user_time_idx
  on public.qr_scan_logs (scanned_by, scanned_at desc);
create index qr_scan_logs_item_idx
  on public.qr_scan_logs (allocation_item_id);

alter table public.qr_scan_logs enable row level security;
revoke all on public.qr_scan_logs from public, anon, authenticated;
grant select on public.qr_scan_logs to authenticated;

create policy qr_scan_logs_read on public.qr_scan_logs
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

-- Harden cancel_load_allocation: block cancellation once physical loading has started.
create or replace function public.cancel_load_allocation(p_allocation_id uuid)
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
  if exists (
    select 1 from public.load_allocation_items
    where allocation_id = v_alloc.id and loading_status <> 'pending'
  ) then
    raise exception 'Cannot cancel allocation after physical loading has started'
      using errcode = '23514';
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

-- Helper: summarize item counts for an allocation.
create function fleetload_private.allocation_loading_counts(p_allocation_id uuid)
returns table (total_count integer, loaded_count integer, unloaded_count integer)
language sql stable security definer set search_path = ''
as $$
  select
    count(*)::integer as total_count,
    count(*) filter (where loading_status in ('loaded','unloaded'))::integer as loaded_count,
    count(*) filter (where loading_status = 'unloaded')::integer as unloaded_count
  from public.load_allocation_items
  where allocation_id = p_allocation_id;
$$;
revoke all on function fleetload_private.allocation_loading_counts(uuid) from public;

-- RPC 1: Verify a QR loading scan (Admin & Warehouse Staff only).
create function public.verify_qr_loading_scan(
  p_allocation_id uuid,
  p_scanned_code text,
  p_verification_method text default 'qr_camera',
  p_notes text default ''
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid;
  v_alloc public.load_allocations%rowtype;
  v_item public.load_allocation_items%rowtype;
  v_cargo public.cargos%rowtype;
  v_code text;
  v_cargo_code text;
  v_method text;
  v_notes text;
  v_blocking_order integer;
  v_out_of_sequence boolean := false;
  v_loaded_total integer;
  v_counts record;
  v_log_id uuid;
begin
  v_uid := fleetload_private.require_planner_role();

  v_code := upper(btrim(coalesce(p_scanned_code, '')));
  if char_length(v_code) < 1 or char_length(v_code) > 200 then
    raise exception 'Scanned QR code must be between 1 and 200 characters' using errcode = '22023';
  end if;
  v_method := coalesce(nullif(btrim(p_verification_method), ''), 'qr_camera');
  if v_method not in ('qr_camera','manual_code') then
    raise exception 'Invalid verification method' using errcode = '22023';
  end if;
  v_notes := left(btrim(coalesce(p_notes, '')), 300);

  select * into v_alloc from public.load_allocations where id = p_allocation_id for update;
  if not found or v_alloc.status <> 'confirmed' then
    raise exception 'Confirmed allocation not found' using errcode = '23514';
  end if;

  -- 1. Try exact unit QR or placement_id match.
  select * into v_item
  from public.load_allocation_items
  where allocation_id = v_alloc.id
    and (upper(qr_code) = v_code or upper(placement_id) = v_code)
  for update;

  -- 2. Fallback: cargo-level QR (FLCGO:<code> or bare cargo_code).
  if not found then
    v_cargo_code := case
      when v_code like 'FLCGO:%' then substr(v_code, 7)
      else v_code
    end;
    select * into v_item
    from public.load_allocation_items
    where allocation_id = v_alloc.id
      and upper(coalesce(cargo_snapshot->>'cargo_code', '')) = v_cargo_code
      and loading_status = 'pending'
    order by loading_order asc
    limit 1
    for update;

    if not found then
      select * into v_item
      from public.load_allocation_items
      where allocation_id = v_alloc.id
        and upper(coalesce(cargo_snapshot->>'cargo_code', '')) = v_cargo_code
      order by loading_order asc
      limit 1
      for update;
    end if;
  end if;

  if not found then
    insert into public.qr_scan_logs (
      allocation_id, scan_type, scan_result, verification_method,
      scanned_code, rejection_reason, scanned_by, notes
    ) values (
      v_alloc.id, 'load', 'rejected', v_method,
      v_code, 'CODE_NOT_IN_ALLOCATION', v_uid, v_notes
    ) returning id into v_log_id;

    select * into v_counts from fleetload_private.allocation_loading_counts(v_alloc.id);
    return jsonb_build_object(
      'ok', false,
      'code', 'CODE_NOT_IN_ALLOCATION',
      'message', 'Kode QR tidak terdaftar pada alokasi ini.',
      'log_id', v_log_id,
      'loaded_count', v_counts.loaded_count,
      'unloaded_count', v_counts.unloaded_count,
      'total_count', v_counts.total_count
    );
  end if;

  if v_item.loading_status = 'loaded' then
    insert into public.qr_scan_logs (
      allocation_id, allocation_item_id, cargo_id, scan_type, scan_result,
      verification_method, scanned_code, rejection_reason, scanned_by, notes
    ) values (
      v_alloc.id, v_item.id, v_item.cargo_id, 'load', 'rejected',
      v_method, v_code, 'DUPLICATE_LOAD', v_uid, v_notes
    ) returning id into v_log_id;

    select * into v_counts from fleetload_private.allocation_loading_counts(v_alloc.id);
    return jsonb_build_object(
      'ok', false,
      'code', 'DUPLICATE_LOAD',
      'message', 'Unit ini sudah diverifikasi muat sebelumnya.',
      'allocation_item_id', v_item.id,
      'placement_id', v_item.placement_id,
      'qr_code', v_item.qr_code,
      'loading_order', v_item.loading_order,
      'cargo_code', v_item.cargo_snapshot->>'cargo_code',
      'cargo_name', v_item.cargo_snapshot->>'cargo_name',
      'cargo_unit_index', v_item.cargo_unit_index,
      'log_id', v_log_id,
      'loaded_count', v_counts.loaded_count,
      'unloaded_count', v_counts.unloaded_count,
      'total_count', v_counts.total_count
    );
  end if;

  if v_item.loading_status = 'unloaded' then
    insert into public.qr_scan_logs (
      allocation_id, allocation_item_id, cargo_id, scan_type, scan_result,
      verification_method, scanned_code, rejection_reason, scanned_by, notes
    ) values (
      v_alloc.id, v_item.id, v_item.cargo_id, 'load', 'rejected',
      v_method, v_code, 'ALREADY_UNLOADED', v_uid, v_notes
    ) returning id into v_log_id;

    select * into v_counts from fleetload_private.allocation_loading_counts(v_alloc.id);
    return jsonb_build_object(
      'ok', false,
      'code', 'ALREADY_UNLOADED',
      'message', 'Unit ini sudah selesai dibongkar.',
      'allocation_item_id', v_item.id,
      'placement_id', v_item.placement_id,
      'qr_code', v_item.qr_code,
      'loading_order', v_item.loading_order,
      'cargo_code', v_item.cargo_snapshot->>'cargo_code',
      'cargo_name', v_item.cargo_snapshot->>'cargo_name',
      'cargo_unit_index', v_item.cargo_unit_index,
      'log_id', v_log_id,
      'loaded_count', v_counts.loaded_count,
      'unloaded_count', v_counts.unloaded_count,
      'total_count', v_counts.total_count
    );
  end if;

  -- Enforce 3D physical support dependency: lower supporting units must be loaded first.
  if v_item.position_y_cm > 0 then
    select sup.loading_order into v_blocking_order
    from public.load_allocation_items sup
    where sup.allocation_id = v_alloc.id
      and sup.id <> v_item.id
      and sup.loading_status = 'pending'
      and sup.position_y_cm + sup.placed_height_cm = v_item.position_y_cm
      and least(v_item.position_x_cm + v_item.placed_width_cm, sup.position_x_cm + sup.placed_width_cm)
          - greatest(v_item.position_x_cm, sup.position_x_cm) > 0
      and least(v_item.position_z_cm + v_item.placed_length_cm, sup.position_z_cm + sup.placed_length_cm)
          - greatest(v_item.position_z_cm, sup.position_z_cm) > 0
    order by sup.loading_order asc
    limit 1;

    if v_blocking_order is not null then
      insert into public.qr_scan_logs (
        allocation_id, allocation_item_id, cargo_id, scan_type, scan_result,
        verification_method, scanned_code, rejection_reason, scanned_by, notes
      ) values (
        v_alloc.id, v_item.id, v_item.cargo_id, 'load', 'rejected',
        v_method, v_code, 'SUPPORT_NOT_LOADED', v_uid, v_notes
      ) returning id into v_log_id;

      select * into v_counts from fleetload_private.allocation_loading_counts(v_alloc.id);
      return jsonb_build_object(
        'ok', false,
        'code', 'SUPPORT_NOT_LOADED',
        'message', format('Muat unit penopang #%s terlebih dahulu sebelum unit ini.', v_blocking_order),
        'blocking_loading_order', v_blocking_order,
        'allocation_item_id', v_item.id,
        'placement_id', v_item.placement_id,
        'qr_code', v_item.qr_code,
        'loading_order', v_item.loading_order,
        'cargo_code', v_item.cargo_snapshot->>'cargo_code',
        'cargo_name', v_item.cargo_snapshot->>'cargo_name',
        'cargo_unit_index', v_item.cargo_unit_index,
        'log_id', v_log_id,
        'loaded_count', v_counts.loaded_count,
        'unloaded_count', v_counts.unloaded_count,
        'total_count', v_counts.total_count
      );
    end if;
  end if;

  select exists (
    select 1 from public.load_allocation_items
    where allocation_id = v_alloc.id
      and loading_status = 'pending'
      and loading_order < v_item.loading_order
  ) into v_out_of_sequence;

  update public.load_allocation_items set
    loading_status = 'loaded',
    loaded_at = now(),
    loaded_by = v_uid
  where id = v_item.id;

  -- Promote cargo master status to 'loaded' only when full cargo quantity is loaded.
  select * into v_cargo from public.cargos where id = v_item.cargo_id for update;
  if found and v_cargo.status in ('pending','allocated') then
    select count(*)::integer into v_loaded_total
    from public.load_allocation_items i
    join public.load_allocations a on a.id = i.allocation_id
    where i.cargo_id = v_cargo.id
      and a.status = 'confirmed'
      and i.loading_status in ('loaded','unloaded');

    if v_loaded_total = v_cargo.quantity then
      update public.cargos set status = 'loaded' where id = v_cargo.id;
    end if;
  end if;

  insert into public.qr_scan_logs (
    allocation_id, allocation_item_id, cargo_id, scan_type, scan_result,
    verification_method, scanned_code, scanned_by, notes
  ) values (
    v_alloc.id, v_item.id, v_item.cargo_id, 'load', 'accepted',
    v_method, v_code, v_uid, v_notes
  ) returning id into v_log_id;

  select * into v_counts from fleetload_private.allocation_loading_counts(v_alloc.id);
  return jsonb_build_object(
    'ok', true,
    'code', 'LOADED',
    'message', case
      when v_out_of_sequence then format('Unit #%s berhasil dimuat (di luar urutan rekomendasi).', v_item.loading_order)
      else format('Unit #%s berhasil dimuat.', v_item.loading_order)
    end,
    'out_of_sequence', v_out_of_sequence,
    'allocation_item_id', v_item.id,
    'placement_id', v_item.placement_id,
    'qr_code', v_item.qr_code,
    'loading_order', v_item.loading_order,
    'cargo_code', v_item.cargo_snapshot->>'cargo_code',
    'cargo_name', v_item.cargo_snapshot->>'cargo_name',
    'cargo_unit_index', v_item.cargo_unit_index,
    'log_id', v_log_id,
    'loaded_count', v_counts.loaded_count,
    'unloaded_count', v_counts.unloaded_count,
    'total_count', v_counts.total_count
  );
end;
$$;
revoke all on function public.verify_qr_loading_scan(uuid,text,text,text) from public, anon;
grant execute on function public.verify_qr_loading_scan(uuid,text,text,text) to authenticated;

-- RPC 2: Verify a QR unloading scan (Admin, Warehouse Staff, or assigned Driver).
create function public.verify_qr_unloading_scan(
  p_allocation_id uuid,
  p_scanned_code text,
  p_verification_method text default 'qr_camera',
  p_notes text default ''
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_role public.fleetload_role;
  v_alloc public.load_allocations%rowtype;
  v_item public.load_allocation_items%rowtype;
  v_cargo public.cargos%rowtype;
  v_code text;
  v_cargo_code text;
  v_method text;
  v_notes text;
  v_blocking_order integer;
  v_out_of_sequence boolean := false;
  v_unloaded_total integer;
  v_counts record;
  v_log_id uuid;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  select p.role into v_role
  from public.profiles p
  where p.id = v_uid and p.is_active;
  if v_role is null or v_role not in ('admin','warehouse_staff','driver') then
    raise exception 'Active authorized user required' using errcode = '42501';
  end if;

  v_code := upper(btrim(coalesce(p_scanned_code, '')));
  if char_length(v_code) < 1 or char_length(v_code) > 200 then
    raise exception 'Scanned QR code must be between 1 and 200 characters' using errcode = '22023';
  end if;
  v_method := coalesce(nullif(btrim(p_verification_method), ''), 'qr_camera');
  if v_method not in ('qr_camera','manual_code') then
    raise exception 'Invalid verification method' using errcode = '22023';
  end if;
  v_notes := left(btrim(coalesce(p_notes, '')), 300);

  select * into v_alloc from public.load_allocations where id = p_allocation_id for update;
  if not found or v_alloc.status <> 'confirmed' then
    raise exception 'Confirmed allocation not found' using errcode = '23514';
  end if;

  if v_role = 'driver' and not exists (
    select 1 from public.fleets f
    where f.id = v_alloc.fleet_id
      and f.is_active
      and f.assigned_driver_id = v_uid
  ) then
    raise exception 'Driver can only unload allocations assigned to their active fleet'
      using errcode = '42501';
  end if;

  -- 1. Try exact unit QR or placement_id match.
  select * into v_item
  from public.load_allocation_items
  where allocation_id = v_alloc.id
    and (upper(qr_code) = v_code or upper(placement_id) = v_code)
  for update;

  -- 2. Fallback: cargo-level QR (FLCGO:<code> or bare cargo_code), LIFO order.
  if not found then
    v_cargo_code := case
      when v_code like 'FLCGO:%' then substr(v_code, 7)
      else v_code
    end;
    select * into v_item
    from public.load_allocation_items
    where allocation_id = v_alloc.id
      and upper(coalesce(cargo_snapshot->>'cargo_code', '')) = v_cargo_code
      and loading_status = 'loaded'
    order by loading_order desc
    limit 1
    for update;

    if not found then
      select * into v_item
      from public.load_allocation_items
      where allocation_id = v_alloc.id
        and upper(coalesce(cargo_snapshot->>'cargo_code', '')) = v_cargo_code
      order by loading_order desc
      limit 1
      for update;
    end if;
  end if;

  if not found then
    insert into public.qr_scan_logs (
      allocation_id, scan_type, scan_result, verification_method,
      scanned_code, rejection_reason, scanned_by, notes
    ) values (
      v_alloc.id, 'unload', 'rejected', v_method,
      v_code, 'CODE_NOT_IN_ALLOCATION', v_uid, v_notes
    ) returning id into v_log_id;

    select * into v_counts from fleetload_private.allocation_loading_counts(v_alloc.id);
    return jsonb_build_object(
      'ok', false,
      'code', 'CODE_NOT_IN_ALLOCATION',
      'message', 'Kode QR tidak terdaftar pada alokasi ini.',
      'log_id', v_log_id,
      'loaded_count', v_counts.loaded_count,
      'unloaded_count', v_counts.unloaded_count,
      'total_count', v_counts.total_count
    );
  end if;

  if v_item.loading_status = 'pending' then
    insert into public.qr_scan_logs (
      allocation_id, allocation_item_id, cargo_id, scan_type, scan_result,
      verification_method, scanned_code, rejection_reason, scanned_by, notes
    ) values (
      v_alloc.id, v_item.id, v_item.cargo_id, 'unload', 'rejected',
      v_method, v_code, 'NOT_LOADED_YET', v_uid, v_notes
    ) returning id into v_log_id;

    select * into v_counts from fleetload_private.allocation_loading_counts(v_alloc.id);
    return jsonb_build_object(
      'ok', false,
      'code', 'NOT_LOADED_YET',
      'message', 'Unit ini belum diverifikasi muat sehingga belum bisa dibongkar.',
      'allocation_item_id', v_item.id,
      'placement_id', v_item.placement_id,
      'qr_code', v_item.qr_code,
      'loading_order', v_item.loading_order,
      'cargo_code', v_item.cargo_snapshot->>'cargo_code',
      'cargo_name', v_item.cargo_snapshot->>'cargo_name',
      'cargo_unit_index', v_item.cargo_unit_index,
      'log_id', v_log_id,
      'loaded_count', v_counts.loaded_count,
      'unloaded_count', v_counts.unloaded_count,
      'total_count', v_counts.total_count
    );
  end if;

  if v_item.loading_status = 'unloaded' then
    insert into public.qr_scan_logs (
      allocation_id, allocation_item_id, cargo_id, scan_type, scan_result,
      verification_method, scanned_code, rejection_reason, scanned_by, notes
    ) values (
      v_alloc.id, v_item.id, v_item.cargo_id, 'unload', 'rejected',
      v_method, v_code, 'DUPLICATE_UNLOAD', v_uid, v_notes
    ) returning id into v_log_id;

    select * into v_counts from fleetload_private.allocation_loading_counts(v_alloc.id);
    return jsonb_build_object(
      'ok', false,
      'code', 'DUPLICATE_UNLOAD',
      'message', 'Unit ini sudah diverifikasi bongkar sebelumnya.',
      'allocation_item_id', v_item.id,
      'placement_id', v_item.placement_id,
      'qr_code', v_item.qr_code,
      'loading_order', v_item.loading_order,
      'cargo_code', v_item.cargo_snapshot->>'cargo_code',
      'cargo_name', v_item.cargo_snapshot->>'cargo_name',
      'cargo_unit_index', v_item.cargo_unit_index,
      'log_id', v_log_id,
      'loaded_count', v_counts.loaded_count,
      'unloaded_count', v_counts.unloaded_count,
      'total_count', v_counts.total_count
    );
  end if;

  -- Enforce reverse 3D physical support dependency: upper cargo must be unloaded first.
  select up.loading_order into v_blocking_order
  from public.load_allocation_items up
  where up.allocation_id = v_alloc.id
    and up.id <> v_item.id
    and up.loading_status = 'loaded'
    and up.position_y_cm = v_item.position_y_cm + v_item.placed_height_cm
    and least(v_item.position_x_cm + v_item.placed_width_cm, up.position_x_cm + up.placed_width_cm)
        - greatest(v_item.position_x_cm, up.position_x_cm) > 0
    and least(v_item.position_z_cm + v_item.placed_length_cm, up.position_z_cm + up.placed_length_cm)
        - greatest(v_item.position_z_cm, up.position_z_cm) > 0
  order by up.loading_order desc
  limit 1;

  if v_blocking_order is not null then
    insert into public.qr_scan_logs (
      allocation_id, allocation_item_id, cargo_id, scan_type, scan_result,
      verification_method, scanned_code, rejection_reason, scanned_by, notes
    ) values (
      v_alloc.id, v_item.id, v_item.cargo_id, 'unload', 'rejected',
      v_method, v_code, 'UPPER_CARGO_STILL_LOADED', v_uid, v_notes
    ) returning id into v_log_id;

    select * into v_counts from fleetload_private.allocation_loading_counts(v_alloc.id);
    return jsonb_build_object(
      'ok', false,
      'code', 'UPPER_CARGO_STILL_LOADED',
      'message', format('Bongkar unit di atasnya (#%s) terlebih dahulu sebelum unit ini.', v_blocking_order),
      'blocking_loading_order', v_blocking_order,
      'allocation_item_id', v_item.id,
      'placement_id', v_item.placement_id,
      'qr_code', v_item.qr_code,
      'loading_order', v_item.loading_order,
      'cargo_code', v_item.cargo_snapshot->>'cargo_code',
      'cargo_name', v_item.cargo_snapshot->>'cargo_name',
      'cargo_unit_index', v_item.cargo_unit_index,
      'log_id', v_log_id,
      'loaded_count', v_counts.loaded_count,
      'unloaded_count', v_counts.unloaded_count,
      'total_count', v_counts.total_count
    );
  end if;

  select exists (
    select 1 from public.load_allocation_items
    where allocation_id = v_alloc.id
      and loading_status = 'loaded'
      and loading_order > v_item.loading_order
  ) into v_out_of_sequence;

  update public.load_allocation_items set
    loading_status = 'unloaded',
    unloaded_at = now(),
    unloaded_by = v_uid
  where id = v_item.id;

  -- Promote cargo master status to 'unloaded' only when full cargo quantity is unloaded.
  select * into v_cargo from public.cargos where id = v_item.cargo_id for update;
  if found and v_cargo.status in ('allocated','loaded','in_transit') then
    select count(*)::integer into v_unloaded_total
    from public.load_allocation_items i
    join public.load_allocations a on a.id = i.allocation_id
    where i.cargo_id = v_cargo.id
      and a.status = 'confirmed'
      and i.loading_status = 'unloaded';

    if v_unloaded_total = v_cargo.quantity then
      update public.cargos set status = 'unloaded' where id = v_cargo.id;
    end if;
  end if;

  insert into public.qr_scan_logs (
    allocation_id, allocation_item_id, cargo_id, scan_type, scan_result,
    verification_method, scanned_code, scanned_by, notes
  ) values (
    v_alloc.id, v_item.id, v_item.cargo_id, 'unload', 'accepted',
    v_method, v_code, v_uid, v_notes
  ) returning id into v_log_id;

  select * into v_counts from fleetload_private.allocation_loading_counts(v_alloc.id);
  return jsonb_build_object(
    'ok', true,
    'code', 'UNLOADED',
    'message', case
      when v_out_of_sequence then format('Unit #%s berhasil dibongkar (di luar urutan LIFO).', v_item.loading_order)
      else format('Unit #%s berhasil dibongkar.', v_item.loading_order)
    end,
    'out_of_sequence', v_out_of_sequence,
    'allocation_item_id', v_item.id,
    'placement_id', v_item.placement_id,
    'qr_code', v_item.qr_code,
    'loading_order', v_item.loading_order,
    'cargo_code', v_item.cargo_snapshot->>'cargo_code',
    'cargo_name', v_item.cargo_snapshot->>'cargo_name',
    'cargo_unit_index', v_item.cargo_unit_index,
    'log_id', v_log_id,
    'loaded_count', v_counts.loaded_count,
    'unloaded_count', v_counts.unloaded_count,
    'total_count', v_counts.total_count
  );
end;
$$;
revoke all on function public.verify_qr_unloading_scan(uuid,text,text,text) from public, anon;
grant execute on function public.verify_qr_unloading_scan(uuid,text,text,text) to authenticated;

commit;
