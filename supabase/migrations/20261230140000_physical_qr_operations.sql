begin;

create table public.cargo_units (
  id uuid primary key default gen_random_uuid(),
  cargo_id uuid not null references public.cargos(id) on delete cascade,
  unit_number integer not null check (unit_number > 0),
  reserved_allocation_id uuid references public.load_allocations(id) on delete restrict,
  unique (cargo_id, unit_number)
);
create index cargo_units_reservation_idx on public.cargo_units(reserved_allocation_id);
alter table public.cargo_units enable row level security;
revoke all on public.cargo_units from public, anon, authenticated;

alter table public.load_allocation_items
  add column cargo_unit_id uuid references public.cargo_units(id) on delete restrict,
  add column physical_unit_number integer,
  add column unit_qr_code text,
  add constraint allocation_physical_unit_unique unique (allocation_id, cargo_unit_id);
create index allocation_unit_qr_idx
  on public.load_allocation_items(allocation_id, unit_qr_code);

create function fleetload_private.reserve_physical_unit()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  capacity integer;
  physical public.cargo_units%rowtype;
begin
  if not exists (select 1 from public.load_allocations a
    where a.id = new.allocation_id and a.status = 'confirmed') then
    if tg_op = 'INSERT' then new.qr_code := 'DRAFT:' || new.id::text; end if;
    return new;
  end if;

  select quantity into strict capacity from public.cargos where id = new.cargo_id for update;
  select u.* into physical from public.cargo_units u
  where u.cargo_id = new.cargo_id and u.reserved_allocation_id is null and u.unit_number <= capacity
  order by (u.unit_number = new.cargo_unit_index) desc, u.unit_number
  limit 1 for update;

  if not found then
    insert into public.cargo_units(cargo_id, unit_number)
    select new.cargo_id, n from generate_series(1, capacity) g(n)
    where not exists (select 1 from public.cargo_units u where u.cargo_id = new.cargo_id and u.unit_number = n)
    order by (n = new.cargo_unit_index) desc, n
    limit 1 returning * into physical;
  end if;
  if physical.id is null then
    raise exception 'No physical cargo unit is available' using errcode = '23514';
  end if;

  update public.cargo_units set reserved_allocation_id = new.allocation_id where id = physical.id;
  new.cargo_unit_id := physical.id;
  new.physical_unit_number := physical.unit_number;
  new.unit_qr_code := 'FLEETLOAD:v1:' || physical.id::text;
  if tg_op = 'INSERT' then new.qr_code := 'ITEM:' || new.id::text; end if;
  return new;
end;
$$;
revoke all on function fleetload_private.reserve_physical_unit() from public, anon, authenticated;

-- Use a trigger name that sorts before the legacy QR assignment trigger.
create trigger allocation_assign_physical_unit before insert on public.load_allocation_items
for each row execute function fleetload_private.reserve_physical_unit();
create trigger allocation_backfill_physical_unit before update of cargo_unit_id on public.load_allocation_items
for each row when (old.cargo_unit_id is null and new.cargo_unit_id is null)
execute function fleetload_private.reserve_physical_unit();
update public.load_allocation_items i set cargo_unit_id = null
where exists (select 1 from public.load_allocations a where a.id = i.allocation_id and a.status = 'confirmed');
drop trigger allocation_backfill_physical_unit on public.load_allocation_items;

create function fleetload_private.release_cancelled_physical_units()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  update public.cargo_units set reserved_allocation_id = null where reserved_allocation_id = old.id;
  return new;
end;
$$;
revoke all on function fleetload_private.release_cancelled_physical_units() from public, anon, authenticated;
create trigger allocation_release_physical_units after update of status on public.load_allocations
for each row when (old.status = 'confirmed' and new.status = 'cancelled')
execute function fleetload_private.release_cancelled_physical_units();

create function fleetload_private.guard_physical_quantity()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if exists (select 1 from public.cargo_units where cargo_id = old.id
      and unit_number > new.quantity and reserved_allocation_id is not null) then
    raise exception 'Quantity would remove a reserved physical unit' using errcode = '23514';
  end if;
  return new;
end;
$$;
revoke all on function fleetload_private.guard_physical_quantity() from public, anon, authenticated;
create trigger cargos_guard_physical_quantity before update of quantity on public.cargos
for each row when (new.quantity < old.quantity)
execute function fleetload_private.guard_physical_quantity();

alter table public.load_allocations
  add column physical_status text not null default 'waiting_loading'
    check (physical_status in ('waiting_loading','loading_in_progress','loading_completed',
      'ready_for_unloading','unloading_in_progress','unloading_completed')),
  add column physical_loaded_at timestamptz,
  add column physical_ready_at timestamptz,
  add column physical_unloaded_at timestamptz,
  add column physical_completed_by uuid references public.profiles(id) on delete restrict;

update public.load_allocations a set physical_status = case
  when not exists(select 1 from public.load_allocation_items i where i.allocation_id=a.id and i.loading_status <> 'unloaded')
    then 'unloading_in_progress'
  when exists(select 1 from public.load_allocation_items i where i.allocation_id=a.id and i.loading_status='unloaded')
    then 'unloading_in_progress'
  else 'loading_in_progress' end
where a.status='confirmed' and exists(
  select 1 from public.load_allocation_items i where i.allocation_id=a.id and i.loading_status <> 'pending'
);

create function fleetload_private.guard_physical_cancellation()
returns trigger language plpgsql set search_path = ''
as $$
begin
  raise exception 'Physical operation already started' using errcode = '23514';
end;
$$;
revoke all on function fleetload_private.guard_physical_cancellation() from public, anon, authenticated;
create trigger prevent_physical_cancellation before update of status on public.load_allocations
for each row when (old.status='confirmed' and new.status='cancelled' and old.physical_status<>'waiting_loading')
execute function fleetload_private.guard_physical_cancellation();
create unique index qr_scan_one_success_idx on public.qr_scan_logs(allocation_item_id,scan_type)
  where scan_result = 'accepted';
alter table public.qr_scan_logs add column idempotency_key uuid;
create unique index qr_scan_retry_key_idx on public.qr_scan_logs(allocation_id,scanned_by,idempotency_key)
  where idempotency_key is not null;

alter function public.verify_qr_loading_scan(uuid,text,text,text) set schema fleetload_private;
alter function public.verify_qr_unloading_scan(uuid,text,text,text) set schema fleetload_private;
revoke all on function fleetload_private.verify_qr_loading_scan(uuid,text,text,text),
  fleetload_private.verify_qr_unloading_scan(uuid,text,text,text) from public, anon, authenticated;

create function fleetload_private.lock_physical_allocation(p_allocation_id uuid)
returns public.load_allocations
language plpgsql security definer set search_path = ''
as $$
declare
  allocation public.load_allocations%rowtype;
begin
  if fleetload_private.active_role() is distinct from 'warehouse_staff' then
    raise exception 'Only active warehouse staff can verify physical cargo' using errcode = '42501';
  end if;
  select * into allocation from public.load_allocations where id = p_allocation_id for update;
  if not found or allocation.status <> 'confirmed' then
    raise exception 'Confirmed allocation not found' using errcode = '23514';
  end if;
  perform 1 from public.fleets f where f.id=allocation.fleet_id and f.is_active
    and f.status <> 'maintenance' for share;
  if not found then
    raise exception 'Vehicle is unavailable for physical operation' using errcode = '23514';
  end if;
  return allocation;
end;
$$;
revoke all on function fleetload_private.lock_physical_allocation(uuid) from public, anon, authenticated;

create function public.transition_physical_operation(p_allocation_id uuid, p_action text)
returns text language plpgsql security definer set search_path = ''
as $$
declare
  allocation public.load_allocations%rowtype;
  next_status text;
begin
  allocation := fleetload_private.lock_physical_allocation(p_allocation_id);
  next_status := case
    when p_action = 'begin_loading' and allocation.physical_status = 'waiting_loading'
      then 'loading_in_progress'
    when p_action = 'complete_loading' and allocation.physical_status = 'loading_in_progress'
      and not exists (select 1 from public.load_allocation_items i
        where i.allocation_id=allocation.id and i.loading_status='pending')
      then 'loading_completed'
    when p_action = 'authorize_unloading' and allocation.physical_status = 'loading_completed'
      then 'ready_for_unloading'
    when p_action = 'begin_unloading' and allocation.physical_status = 'ready_for_unloading'
      then 'unloading_in_progress'
    when p_action = 'complete_unloading' and allocation.physical_status = 'unloading_in_progress'
      and not exists (select 1 from public.load_allocation_items i
        where i.allocation_id=allocation.id and i.loading_status <> 'unloaded')
      then 'unloading_completed'
  end;
  if next_status is null or allocation.allocated_quantity < 1 then
    raise exception 'Invalid physical operation transition or outstanding units' using errcode='23514';
  end if;
  update public.load_allocations set physical_status = next_status,
    physical_loaded_at = case when next_status='loading_completed' then now() else physical_loaded_at end,
    physical_ready_at = case when next_status='ready_for_unloading' then now() else physical_ready_at end,
    physical_unloaded_at = case when next_status='unloading_completed' then now() else physical_unloaded_at end,
    physical_completed_by = case when next_status='unloading_completed' then auth.uid() else physical_completed_by end
  where id=allocation.id;
  -- Active reservations remain committed to the confirmed allocation until shipment finalization.
  return next_status;
end;
$$;
revoke all on function public.transition_physical_operation(uuid,text) from public, anon;
grant execute on function public.transition_physical_operation(uuid,text) to authenticated;

create function fleetload_private.verify_physical_scan(
  p_allocation_id uuid, p_scan_type text, p_scanned_code text,
  p_verification_method text, p_notes text, p_idempotency_key uuid
) returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  allocation public.load_allocations%rowtype;
  item public.load_allocation_items%rowtype;
  prior public.qr_scan_logs%rowtype;
  counts record;
  outcome text;
  accepted boolean := false;
  blocked integer;
  log_id uuid;
  unit_code text := btrim(coalesce(p_scanned_code,''));
begin
  allocation := fleetload_private.lock_physical_allocation(p_allocation_id);
  if p_idempotency_key is not null then
    select * into prior from public.qr_scan_logs where allocation_id=allocation.id and
      scanned_by=auth.uid() and idempotency_key=p_idempotency_key;
    if found then
      if prior.scan_type <> p_scan_type or prior.scanned_code is distinct from unit_code then
        raise exception 'Retry key belongs to another scan' using errcode='22023';
      end if;
      select * into counts from fleetload_private.allocation_loading_counts(allocation.id);
      select * into item from public.load_allocation_items where id=prior.allocation_item_id;
      return jsonb_build_object('ok',prior.scan_result='accepted',
        'code',coalesce(prior.rejection_reason,case when p_scan_type='load' then 'LOADED' else 'UNLOADED' end),
        'message',case when prior.scan_result='accepted' then 'Verifikasi sudah tersimpan.' else 'Pemindaian sebelumnya ditolak.' end,
        'placement_id',item.placement_id,'log_id',prior.id,
        'loaded_count',counts.loaded_count,'unloaded_count',counts.unloaded_count,'total_count',counts.total_count);
    end if;
  end if;

  if (p_scan_type = 'load' and allocation.physical_status <> 'loading_in_progress') or
     (p_scan_type = 'unload' and allocation.physical_status <> 'unloading_in_progress') then
    raise exception 'Physical operation is not open for this scan' using errcode='23514';
  end if;

  select i.* into item from public.load_allocation_items i
  join public.cargo_units u on u.id = i.cargo_unit_id and u.reserved_allocation_id = i.allocation_id
  join public.cargo_reservations r on r.allocation_id = i.allocation_id and r.cargo_id = i.cargo_id and r.status='active'
  where i.allocation_id=allocation.id and i.unit_qr_code=unit_code
    and unit_code ~ '^FLEETLOAD:v1:[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
  for update of i, u;

if unit_code = '' or char_length(unit_code) > 200 or
     p_verification_method not in ('qr_camera','manual_code') or p_verification_method is null then
    raise exception 'Invalid scan parameters' using errcode = '22023';
  end if;

  if item.id is null then
    outcome := 'CODE_NOT_IN_ALLOCATION';
  elsif p_scan_type='load' and item.loading_status <> 'pending' then
    outcome := case when item.loading_status='unloaded' then 'ALREADY_UNLOADED' else 'DUPLICATE_LOAD' end;
  elsif p_scan_type='unload' and item.loading_status <> 'loaded' then
    outcome := case when item.loading_status='pending' then 'NOT_LOADED_YET' else 'DUPLICATE_UNLOAD' end;
  else
    select i.loading_order into blocked
    from public.load_allocation_items i where i.allocation_id=allocation.id and i.id<>item.id
      and ((p_scan_type='load' and i.loading_status<>'loaded'
          and abs(i.position_y_cm + i.placed_height_cm - item.position_y_cm) <= 0.01)
        or (p_scan_type='unload' and i.loading_status='loaded'
          and abs(item.position_y_cm + item.placed_height_cm - i.position_y_cm) <= 0.01))
      and least(item.position_x_cm + item.placed_width_cm, i.position_x_cm + i.placed_width_cm)
        > greatest(item.position_x_cm, i.position_x_cm)
      and least(item.position_z_cm + item.placed_length_cm, i.position_z_cm + i.placed_length_cm)
        > greatest(item.position_z_cm, i.position_z_cm)
    order by i.loading_order limit 1;
    if blocked is not null then
      outcome := case when p_scan_type='load' then 'SUPPORT_NOT_LOADED' else 'UPPER_CARGO_STILL_LOADED' end;
    else
      outcome := case when p_scan_type='load' then 'LOADED' else 'UNLOADED' end;
      accepted := true;
      update public.load_allocation_items set
        loading_status=case when p_scan_type='load' then 'loaded' else 'unloaded' end,
        loaded_at=case when p_scan_type='load' then now() else loaded_at end,
        loaded_by=case when p_scan_type='load' then auth.uid() else loaded_by end,
        unloaded_at=case when p_scan_type='unload' then now() else unloaded_at end,
        unloaded_by=case when p_scan_type='unload' then auth.uid() else unloaded_by end
      where id=item.id;
      perform 1 from public.cargos where id=item.cargo_id for update;
      update public.cargos c set status=case when p_scan_type='load' then 'loaded' else 'unloaded' end
      where c.id=item.cargo_id
        and ((p_scan_type='load' and c.status in ('pending','allocated')) or
          (p_scan_type='unload' and c.status in ('allocated','loaded','in_transit')))
        and c.quantity = (select count(*) from public.load_allocation_items x
          join public.cargo_units own on own.id=x.cargo_unit_id and own.reserved_allocation_id=x.allocation_id
          where x.cargo_id=c.id and (x.loading_status='unloaded' or
            (p_scan_type='load' and x.loading_status='loaded')));
    end if;
  end if;

  insert into public.qr_scan_logs(allocation_id,allocation_item_id,cargo_id,scan_type,scan_result,
    verification_method,scanned_code,rejection_reason,scanned_by,notes,idempotency_key)
  values(allocation.id,item.id,item.cargo_id,p_scan_type,case when accepted then 'accepted' else 'rejected' end,
    p_verification_method,case when item.id is null then '[kode tidak cocok]' else unit_code end,
    case when not accepted then outcome end,auth.uid(),left(btrim(coalesce(p_notes,'')),300),
    case when item.id is not null then p_idempotency_key end)
  returning id into log_id;

  select * into counts from fleetload_private.allocation_loading_counts(allocation.id);
  return jsonb_build_object('ok',accepted,'code',outcome,'message',case outcome
      when 'LOADED' then format('Unit #%s dimuat.',item.loading_order)
      when 'UNLOADED' then format('Unit #%s dibongkar.',item.loading_order)
      when 'CODE_NOT_IN_ALLOCATION' then 'Gunakan label unit dari alokasi ini.'
      when 'SUPPORT_NOT_LOADED' then format('Muat penopang #%s terlebih dahulu.',blocked)
      when 'UPPER_CARGO_STILL_LOADED' then format('Bongkar unit di atasnya (#%s) terlebih dahulu.',blocked)
      when 'NOT_LOADED_YET' then 'Unit belum dimuat.'
      when 'DUPLICATE_LOAD' then 'Unit sudah dimuat.'
      else 'Unit sudah dibongkar.' end,
    'allocation_item_id',item.id,'placement_id',item.placement_id,'qr_code',item.unit_qr_code,
    'loading_order',item.loading_order,'cargo_code',item.cargo_snapshot->>'cargo_code',
    'cargo_name',item.cargo_snapshot->>'cargo_name','cargo_unit_index',item.physical_unit_number,
    'blocking_loading_order',blocked,'log_id',log_id,
    'loaded_count',counts.loaded_count,'unloaded_count',counts.unloaded_count,'total_count',counts.total_count);

end;
$$;
revoke all on function fleetload_private.verify_physical_scan(uuid,text,text,text,text,uuid) from public, anon, authenticated;

create function public.verify_qr_loading_scan(
  p_allocation_id uuid, p_scanned_code text, p_verification_method text default 'qr_camera',
  p_notes text default '', p_idempotency_key uuid default null
) returns jsonb language sql security definer set search_path = ''
as $$
  select fleetload_private.verify_physical_scan(p_allocation_id,'load',
    p_scanned_code,p_verification_method,p_notes,p_idempotency_key);
$$;
create function public.verify_qr_unloading_scan(
  p_allocation_id uuid, p_scanned_code text, p_verification_method text default 'qr_camera',
  p_notes text default '', p_idempotency_key uuid default null
) returns jsonb language sql security definer set search_path = ''
as $$
  select fleetload_private.verify_physical_scan(p_allocation_id,'unload',
    p_scanned_code,p_verification_method,p_notes,p_idempotency_key);
$$;
revoke all on function public.verify_qr_loading_scan(uuid,text,text,text,uuid),
  public.verify_qr_unloading_scan(uuid,text,text,text,uuid) from public, anon;
grant execute on function public.verify_qr_loading_scan(uuid,text,text,text,uuid),
  public.verify_qr_unloading_scan(uuid,text,text,text,uuid) to authenticated;

commit;


