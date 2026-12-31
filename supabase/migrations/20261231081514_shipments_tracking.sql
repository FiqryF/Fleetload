begin;

alter table public.load_allocations drop constraint load_allocations_status_check,
  add constraint load_allocations_status_check check (status in ('draft','confirmed','cancelled','fulfilled'));
alter table public.cargo_units add column delivered_at timestamptz;

create sequence fleetload_private.shipment_code_seq;
create table public.shipments (
  id uuid primary key default gen_random_uuid(),
  shipment_code text not null unique default ('SH-' || nextval('fleetload_private.shipment_code_seq')),
  allocation_id uuid not null references public.load_allocations(id) on delete restrict,
  fleet_id uuid not null references public.fleets(id) on delete restrict,
  driver_id uuid not null references public.profiles(id) on delete restrict,
  vehicle_name text not null, license_plate text not null, driver_name text not null,
  origin_name text not null check (char_length(trim(origin_name)) between 1 and 120),
  origin_address text not null check (char_length(origin_address) <= 300),
  origin_latitude double precision not null check (origin_latitude between -90 and 90),
  origin_longitude double precision not null check (origin_longitude between -180 and 180),
  destination_name text not null check (char_length(trim(destination_name)) between 1 and 120),
  destination_address text not null check (char_length(destination_address) <= 300),
  destination_latitude double precision not null check (destination_latitude between -90 and 90),
  destination_longitude double precision not null check (destination_longitude between -180 and 180),
  scheduled_departure_at timestamptz not null check (isfinite(scheduled_departure_at)),
  departed_at timestamptz, arrived_at timestamptz, completed_at timestamptz,
  estimated_distance_km numeric check (estimated_distance_km between 0 and 50000),
  estimated_duration_seconds integer check (estimated_duration_seconds between 0 and 2592000),
  status text not null check (status in
    ('scheduled','ready_to_depart','in_transit','arrived','unloading','completed','cancelled')),
  notes text not null default '' check (char_length(notes) <= 500),
  created_by uuid not null references public.profiles(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint shipment_distinct_points check
    ((origin_latitude, origin_longitude) <> (destination_latitude, destination_longitude))
);
create unique index shipments_active_allocation on public.shipments(allocation_id)
  where status not in ('completed','cancelled');
create unique index shipments_active_fleet on public.shipments(fleet_id)
  where status not in ('completed','cancelled');
create unique index shipments_active_driver on public.shipments(driver_id)
  where status not in ('completed','cancelled');
create index shipments_driver_history on public.shipments(driver_id, scheduled_departure_at desc, id);
create index shipments_schedule on public.shipments(scheduled_departure_at desc,id);
create index shipments_status_schedule on public.shipments(status,scheduled_departure_at desc,id);
create trigger shipments_timestamp before update on public.shipments
  for each row execute function public.set_profile_updated_at();

create table public.shipment_events (
  id bigint generated always as identity primary key,
  shipment_id uuid not null references public.shipments(id) on delete restrict,
  event_type text not null,
  previous_status text,
  new_status text not null,
  performed_by uuid not null references public.profiles(id) on delete restrict,
  created_at timestamptz not null default clock_timestamp()
);
create index shipment_events_history on public.shipment_events(shipment_id,id desc);

create table public.shipment_locations (
  id bigint generated always as identity primary key,
  shipment_id uuid not null references public.shipments(id) on delete restrict,
  driver_id uuid not null references public.profiles(id) on delete restrict,
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  accuracy_m double precision not null check (accuracy_m between 0 and 100),
  speed_mps double precision check (speed_mps between 0 and 100),
  heading_degrees double precision check (heading_degrees >= 0 and heading_degrees < 360),
  recorded_at timestamptz not null check (isfinite(recorded_at)),
  received_at timestamptz not null default clock_timestamp(),
  unique (shipment_id,recorded_at)
);
create table public.shipment_latest_locations (
  shipment_id uuid primary key references public.shipments(id) on delete restrict,
  location_id bigint not null references public.shipment_locations(id) on delete restrict,
  latitude double precision not null, longitude double precision not null,
  accuracy_m double precision not null, heading_degrees double precision,
  recorded_at timestamptz not null, received_at timestamptz not null
);

alter table public.shipments enable row level security;
alter table public.shipment_events enable row level security;
alter table public.shipment_locations enable row level security;
alter table public.shipment_latest_locations enable row level security;
revoke all on public.shipments, public.shipment_events, public.shipment_locations,
  public.shipment_latest_locations from public, anon, authenticated;
grant select on public.shipments, public.shipment_events, public.shipment_latest_locations to authenticated;
create policy shipments_read on public.shipments for select to authenticated using
  ((select fleetload_private.active_role()) in ('admin','warehouse_staff') or
    ((select fleetload_private.active_role())='driver' and driver_id=(select auth.uid())));
create policy shipment_events_read on public.shipment_events for select to authenticated using
  (exists(select 1 from public.shipments s where s.id=shipment_id));
create policy shipment_latest_read on public.shipment_latest_locations for select to authenticated using
  (exists(select 1 from public.shipments s where s.id=shipment_id));
create policy shipment_driver_allocation on public.load_allocations for select to authenticated using
  ((select fleetload_private.active_role())='driver' and exists (
    select 1 from public.shipments s where s.allocation_id=load_allocations.id
    and s.driver_id=(select auth.uid()) and s.status<>'cancelled'));
create policy shipment_driver_allocation_items on public.load_allocation_items for select to authenticated using
  ((select fleetload_private.active_role())='driver' and exists (
    select 1 from public.shipments s where s.allocation_id=load_allocation_items.allocation_id
    and s.driver_id=(select auth.uid()) and s.status<>'cancelled'));

create function fleetload_private.record_shipment_event() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  insert into public.shipment_events(shipment_id,event_type,previous_status,new_status,performed_by)
  values (new.id,case when tg_op='INSERT' then 'scheduled'
    when old.status=new.status then 'updated' else new.status end,
    case when tg_op='UPDATE' then old.status end,new.status,auth.uid());
  if tg_op='INSERT' and new.status='ready_to_depart' then
    insert into public.shipment_events(shipment_id,event_type,previous_status,new_status,performed_by)
    values(new.id,'ready_to_depart','scheduled',new.status,auth.uid());
  end if;
  return new;
end;
$$;
create trigger shipment_event after insert or update on public.shipments
  for each row execute function fleetload_private.record_shipment_event();

create function fleetload_private.guard_shipment_fleet() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  if (new.status <> 'in_use' or not new.is_active or new.assigned_driver_id is distinct from old.assigned_driver_id)
     and exists(select 1 from public.shipments s where s.fleet_id=old.id
       and s.status not in ('completed','cancelled')) then
    raise exception 'Armada masih dipakai oleh pengiriman aktif' using errcode='23514';
  end if;
  return new;
end;
$$;
create trigger shipment_guard_fleet before update of status,is_active,assigned_driver_id on public.fleets
  for each row execute function fleetload_private.guard_shipment_fleet();

create function fleetload_private.guard_shipment_allocation() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  if old.status='fulfilled' and new.status is distinct from old.status then
    raise exception 'Alokasi terkirim tidak dapat diubah' using errcode='23514';
  end if;
  if new.status='cancelled' and exists(select 1 from public.shipments s where s.allocation_id=old.id
    and s.status not in ('completed','cancelled')) then
    raise exception 'Batalkan pengiriman sebelum membatalkan alokasi' using errcode='23514';
  end if;
  if new.physical_status='ready_for_unloading' and old.physical_status is distinct from new.physical_status
    and exists(select 1 from public.shipments s where s.allocation_id=old.id
      and s.status not in ('cancelled','completed') and s.status<>'arrived') then
    raise exception 'Pengemudi harus melaporkan tiba sebelum bongkar' using errcode='23514';
  end if;
  return new;
end;
$$;
create trigger shipment_guard_allocation before update of status,physical_status on public.load_allocations
  for each row execute function fleetload_private.guard_shipment_allocation();

-- Lock order for dispatch and QR mutations is allocation, fleet, shipment, cargo.
create function fleetload_private.sync_shipment_physical() returns trigger
language plpgsql security definer set search_path='' as $$
declare s public.shipments; cargo uuid; done_at timestamptz;
begin
  select * into s from public.shipments
  where allocation_id=new.id and status not in ('cancelled','completed') for update;
  if not found then return new; end if;
  if new.physical_status='loading_completed' and s.status='scheduled' then
    update public.shipments set status='ready_to_depart' where id=s.id;
  elsif new.physical_status='unloading_in_progress' then
    if s.status<>'arrived' then raise exception 'Pengiriman belum tiba' using errcode='23514'; end if;
    update public.shipments set status='unloading' where id=s.id;
  elsif new.physical_status='unloading_completed' then
    if s.status<>'unloading' or
      (select count(*) from public.load_allocation_items
        where allocation_id=new.id and loading_status='unloaded' and cargo_unit_id is not null)
        <> new.allocated_quantity then
      raise exception 'Verifikasi bongkar belum lengkap' using errcode='23514';
    end if;
    done_at := clock_timestamp();
    for cargo in select cargo_id from public.cargo_reservations
      where allocation_id=new.id and status='active' order by cargo_id loop
      perform 1 from public.cargos where id=cargo for update;
    end loop;
    update public.cargo_units set delivered_at=done_at where reserved_allocation_id=new.id;
    update public.cargo_reservations set status='released',released_at=done_at
      where allocation_id=new.id and status='active';
    update public.cargos c set status=case
      when (select count(*) from public.cargo_units u where u.cargo_id=c.id and u.delivered_at is not null)=c.quantity
        then 'delivered'
      when (select count(*) from public.cargo_units u where u.cargo_id=c.id and u.reserved_allocation_id is not null)<c.quantity
        then 'pending'
      else 'allocated' end
    where c.id in (select r.cargo_id from public.cargo_reservations r where r.allocation_id=new.id);
    update public.load_allocations set status='fulfilled' where id=new.id;
    update public.shipments set status='completed',completed_at=done_at where id=s.id;
    update public.fleets set status='available' where id=s.fleet_id and status='in_use';
  end if;
  return new;
end;
$$;
create trigger shipment_sync_physical after update of physical_status on public.load_allocations
  for each row when (old.physical_status is distinct from new.physical_status)
  execute function fleetload_private.sync_shipment_physical();

-- The physical QR lock must be exclusive on the fleet before finalization upgrades it.
create or replace function fleetload_private.lock_physical_allocation(p_allocation_id uuid)
returns public.load_allocations language plpgsql security definer set search_path='' as $$
declare a public.load_allocations;
begin
  if fleetload_private.active_role() is distinct from 'warehouse_staff' then
    raise exception 'Only active warehouse staff can verify physical cargo' using errcode='42501';
  end if;
  select * into a from public.load_allocations where id=p_allocation_id for update;
  if not found or a.status not in ('confirmed','fulfilled') then
    raise exception 'Confirmed allocation not found' using errcode='23514';
  end if;
  perform 1 from public.fleets where id=a.fleet_id and is_active and status<>'maintenance' for update;
  if not found and a.status <> 'fulfilled' then
    raise exception 'Vehicle is unavailable for physical operation' using errcode='23514';
  end if;
  return a;
end;
$$;

-- Report unavailable units to the existing planner even after reservations are released.
create or replace function public.cargo_active_reservations()
returns table(cargo_id uuid,reserved_quantity integer)
language plpgsql stable security definer set search_path='' as $$
begin
  perform fleetload_private.require_planner_role();
  return query select u.cargo_id,count(*)::integer from public.cargo_units u
    where u.reserved_allocation_id is not null group by u.cargo_id;
end;
$$;

create function public.save_shipment(p_id uuid, p_allocation_id uuid,
  p_origin_name text, p_origin_address text, p_origin_latitude double precision, p_origin_longitude double precision,
  p_destination_name text, p_destination_address text, p_destination_latitude double precision, p_destination_longitude double precision,
  p_departure timestamptz, p_notes text, p_distance_km numeric, p_duration_seconds integer)
returns public.shipments language plpgsql security definer set search_path='' as $$
declare a public.load_allocations; f public.fleets; driver public.profiles; s public.shipments;
begin
  if fleetload_private.active_role() is distinct from 'admin' then
    raise exception 'Hanya admin dapat mengelola pengiriman' using errcode='42501';
  end if;
  if p_id is not null then
    select allocation_id into p_allocation_id from public.shipments where id=p_id;
  end if;
  select * into a from public.load_allocations where id=p_allocation_id for update;
  if not found or a.status<>'confirmed' or a.allocated_quantity<1 or
      a.physical_status not in ('waiting_loading','loading_in_progress','loading_completed') then
    raise exception 'Pilih alokasi terkonfirmasi yang belum masuk tahap bongkar' using errcode='23514';
  end if;
  select * into f from public.fleets where id=a.fleet_id for update;
  if not found or not f.is_active or (p_id is null and f.status<>'available') then
    raise exception 'Armada tidak tersedia' using errcode='23514';
  end if;
  select * into driver from public.profiles where id=f.assigned_driver_id and is_active and role='driver' for share;
  if not found then raise exception 'Tugaskan pengemudi aktif pada armada ini' using errcode='23514'; end if;
  if p_id is null then
    update public.fleets set status='in_use' where id=f.id;
    insert into public.shipments(allocation_id,fleet_id,driver_id,vehicle_name,license_plate,driver_name,
      origin_name,origin_address,origin_latitude,origin_longitude,destination_name,destination_address,
      destination_latitude,destination_longitude,scheduled_departure_at,notes,
      estimated_distance_km,estimated_duration_seconds,status,created_by)
    values(a.id,f.id,driver.id,f.vehicle_name,f.license_plate,driver.full_name,
      trim(p_origin_name),trim(p_origin_address),p_origin_latitude,p_origin_longitude,
      trim(p_destination_name),trim(p_destination_address),p_destination_latitude,p_destination_longitude,
      p_departure,trim(p_notes),p_distance_km,p_duration_seconds,
      case when a.physical_status='loading_completed' then 'ready_to_depart' else 'scheduled' end,auth.uid())
    returning * into s;
  else
    update public.shipments set origin_name=trim(p_origin_name),origin_address=trim(p_origin_address),
      origin_latitude=p_origin_latitude,origin_longitude=p_origin_longitude,
      destination_name=trim(p_destination_name),destination_address=trim(p_destination_address),
      destination_latitude=p_destination_latitude,destination_longitude=p_destination_longitude,
      scheduled_departure_at=p_departure,notes=trim(p_notes),
      estimated_distance_km=p_distance_km,estimated_duration_seconds=p_duration_seconds
    where id=p_id and driver_id=driver.id and status in ('scheduled','ready_to_depart')
    returning * into s;
    if not found then raise exception 'Pengiriman sudah tidak dapat diedit' using errcode='23514'; end if;
  end if;
  return s;
end;
$$;

create function public.transition_shipment(p_id uuid,p_action text)
returns public.shipments language plpgsql security definer set search_path='' as $$
declare s public.shipments; a public.load_allocations; f public.fleets;
  caller public.fleetload_role := fleetload_private.active_role();
begin
  select * into s from public.shipments where id=p_id and
    ((caller='admin' and p_action='cancel') or
     (caller='driver' and driver_id=auth.uid() and p_action in ('depart','arrive')));
  if not found then raise exception 'Akses pengiriman ditolak' using errcode='42501'; end if;
  select * into a from public.load_allocations where id=s.allocation_id for update;
  select * into f from public.fleets where id=s.fleet_id for update;
  select * into s from public.shipments where id=p_id for update;
  if (p_action='cancel' and s.status='cancelled') or
     (p_action='depart' and s.status='in_transit') or
     (p_action='arrive' and s.status in ('arrived','unloading','completed')) then return s; end if;
  if a.status<>'confirmed' or f.status<>'in_use' or not f.is_active or f.assigned_driver_id<>s.driver_id then
    raise exception 'Penugasan pengiriman tidak lagi aktif' using errcode='23514';
  end if;
  if p_action='cancel' and s.status='scheduled' and a.physical_status='waiting_loading' then
    update public.shipments set status='cancelled' where id=s.id returning * into s;
    update public.fleets set status='available' where id=f.id;
  elsif p_action='depart' and s.status='ready_to_depart' and a.physical_status='loading_completed'
    and not exists(select 1 from public.load_allocation_items where allocation_id=a.id and loading_status<>'loaded') then
    update public.shipments set status='in_transit',departed_at=clock_timestamp()
      where id=s.id returning * into s;
  elsif p_action='arrive' and s.status='in_transit' and a.physical_status='loading_completed' then
    update public.shipments set status='arrived',arrived_at=clock_timestamp()
      where id=s.id returning * into s;
    update public.load_allocations set physical_status='ready_for_unloading',physical_ready_at=clock_timestamp()
      where id=a.id;
  else
    raise exception 'Perpindahan status belum diizinkan untuk tahap ini' using errcode='23514';
  end if;
  return s;
end;
$$;

create function public.submit_shipment_location(p_id uuid,p_latitude double precision,
  p_longitude double precision,p_accuracy double precision,p_speed double precision,
  p_heading double precision,p_recorded_at timestamptz)
returns public.shipment_latest_locations language plpgsql security definer set search_path='' as $$
declare s public.shipments; latest public.shipment_latest_locations; sample public.shipment_locations;
begin
  if fleetload_private.active_role() is distinct from 'driver' then
    raise exception 'Pelacakan hanya untuk pengemudi aktif' using errcode='42501';
  end if;
  select * into s from public.shipments where id=p_id and driver_id=auth.uid() for update;
  if not found then raise exception 'Penugasan pengiriman tidak ditemukan' using errcode='42501'; end if;
  if s.status<>'in_transit' then raise exception 'Perjalanan tidak aktif' using errcode='23514'; end if;
  if p_latitude is null or p_longitude is null or p_accuracy is null or p_recorded_at is null
    or not (p_latitude between -90 and 90 and p_longitude between -180 and 180
      and p_accuracy between 0 and 100 and isfinite(p_recorded_at))
    or p_recorded_at < greatest(clock_timestamp()-interval '2 minutes',s.departed_at-interval '5 seconds')
    or p_recorded_at > clock_timestamp()+interval '20 seconds' then
    raise exception 'Koordinat, akurasi, atau waktu GPS tidak valid' using errcode='22023';
  end if;
  select * into latest from public.shipment_latest_locations where shipment_id=s.id;
  if found and (p_recorded_at <= latest.recorded_at or latest.received_at > clock_timestamp()-interval '8 seconds') then
    return latest;
  end if;
  insert into public.shipment_locations(shipment_id,driver_id,latitude,longitude,accuracy_m,speed_mps,
    heading_degrees,recorded_at)
  values(s.id,auth.uid(),p_latitude,p_longitude,p_accuracy,p_speed,p_heading,p_recorded_at)
  returning * into sample;
  insert into public.shipment_latest_locations values(s.id,sample.id,sample.latitude,sample.longitude,
    sample.accuracy_m,sample.heading_degrees,sample.recorded_at,sample.received_at)
  on conflict(shipment_id) do update set location_id=excluded.location_id,latitude=excluded.latitude,
    longitude=excluded.longitude,accuracy_m=excluded.accuracy_m,heading_degrees=excluded.heading_degrees,
    recorded_at=excluded.recorded_at,received_at=excluded.received_at returning * into latest;
  return latest;
end;
$$;

create function public.shipment_summary(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare a_id uuid; caller public.fleetload_role:=fleetload_private.active_role(); result jsonb;
begin
  select allocation_id into a_id from public.shipments where id=p_id and
    (caller in ('admin','warehouse_staff') or (caller='driver' and driver_id=auth.uid()));
  if not found then raise exception 'Akses pengiriman ditolak' using errcode='42501'; end if;
  select jsonb_build_object('allocation_code',a.allocation_code,'physical_status',a.physical_status,
    'total',a.allocated_quantity,'loaded',counts.loaded_count,'unloaded',counts.unloaded_count,
    'cargo',coalesce((select jsonb_agg(g order by g.name) from
      (select cargo_snapshot->>'cargo_name' as name,count(*) as quantity
       from public.load_allocation_items where allocation_id=a.id group by 1) g),'[]'::jsonb))
  into result from public.load_allocations a cross join lateral fleetload_private.allocation_loading_counts(a.id) counts
  where a.id=a_id;
  return result;
end;
$$;

create function public.shipment_statistics()
returns table(status text,total bigint) language sql stable security invoker set search_path='' as $$
  select s.status,count(*) from public.shipments s group by s.status
$$;

create function public.shipment_location_history(
  p_id uuid, p_before timestamptz default null, p_limit integer default 30
) returns setof public.shipment_locations language plpgsql stable security definer set search_path='' as $$
declare caller public.fleetload_role := fleetload_private.active_role();
begin
  if not exists (select 1 from public.shipments s where s.id=p_id and
    (caller in ('admin','warehouse_staff') or (caller='driver' and s.driver_id=auth.uid()))) then
    raise exception 'Akses pengiriman ditolak' using errcode='42501';
  end if;
  return query select l.* from public.shipment_locations l where l.shipment_id=p_id
    and (p_before is null or l.recorded_at<p_before) order by l.recorded_at desc
    limit greatest(1,least(coalesce(p_limit,30),100));
end;
$$;

revoke all on function fleetload_private.record_shipment_event(),fleetload_private.guard_shipment_fleet(),
  fleetload_private.guard_shipment_allocation(),fleetload_private.sync_shipment_physical() from public,anon,authenticated;
revoke all on function
  public.save_shipment(uuid,uuid,text,text,double precision,double precision,text,text,double precision,double precision,timestamptz,text,numeric,integer),
  public.transition_shipment(uuid,text),
  public.submit_shipment_location(uuid,double precision,double precision,double precision,double precision,double precision,timestamptz),
  public.shipment_summary(uuid),public.shipment_statistics(),
  public.shipment_location_history(uuid,timestamptz,integer) from public,anon;
grant execute on function
  public.save_shipment(uuid,uuid,text,text,double precision,double precision,text,text,double precision,double precision,timestamptz,text,numeric,integer),
  public.transition_shipment(uuid,text),
  public.submit_shipment_location(uuid,double precision,double precision,double precision,double precision,double precision,timestamptz),
  public.shipment_summary(uuid),public.shipment_statistics(),
  public.shipment_location_history(uuid,timestamptz,integer) to authenticated;

do $$
begin
  if exists(select 1 from pg_catalog.pg_publication where pubname='supabase_realtime' and not puballtables) then
    alter publication supabase_realtime add table public.shipments,public.shipment_latest_locations;
  end if;
end;
$$;

commit;
