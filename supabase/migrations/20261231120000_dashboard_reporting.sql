begin;

create index fleets_reporting_date on public.fleets(created_at desc,id);
create index cargos_reporting_date on public.cargos(created_at desc,id);

create function fleetload_private.compartment_m3(snapshot jsonb)
returns numeric language sql immutable set search_path='' as $$
  select coalesce(snapshot->>'packed_width_cm',snapshot->>'cargo_width_cm')::numeric
       * coalesce(snapshot->>'packed_height_cm',snapshot->>'cargo_height_cm')::numeric
       * coalesce(snapshot->>'packed_length_cm',snapshot->>'cargo_length_cm')::numeric / 1000000
$$;
revoke all on function fleetload_private.compartment_m3(jsonb) from public,anon;
grant execute on function fleetload_private.compartment_m3(jsonb) to authenticated;

create function public.operations_dashboard()
returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare
  actor public.fleetload_role := fleetload_private.active_role();
  result jsonb;
begin
  if actor is null then raise exception 'Active account required' using errcode='42501'; end if;
  with fleets as (
    select case when is_active then status else 'inactive' end as status, count(*) as n
    from public.fleets group by 1
  ), cargo_progress as (
    select i.cargo_id,
      count(*) filter (where a.status='confirmed' and i.loading_status='pending') as allocated,
      count(*) filter (where a.status='confirmed' and i.loading_status='loaded') as loaded,
      count(*) filter (where i.loading_status='unloaded') as unloaded
    from public.load_allocation_items i join public.load_allocations a on a.id=i.allocation_id
    where actor <> 'driver' and a.status in ('confirmed','fulfilled')
    group by i.cargo_id
  ), inventory as (
    select count(*) as records, coalesce(sum(c.quantity),0) as units,
      coalesce(sum(greatest(c.quantity-coalesce(p.allocated,0)-coalesce(p.loaded,0)-coalesce(p.unloaded,0),0)),0) as pending,
      coalesce(sum(p.allocated),0) as allocated, coalesce(sum(p.loaded),0) as loaded,
      coalesce(sum(p.unloaded),0) as unloaded,
      coalesce(sum(c.total_weight_kg),0) as weight,coalesce(sum(c.total_volume_m3),0) as volume
    from public.cargos c left join cargo_progress p on p.cargo_id=c.id
  ), allocation_stats as (
    select count(*) filter(where status='confirmed') as confirmed,
      count(*) filter(where status='draft') as draft,
      count(*) filter(where status='cancelled') as cancelled,
      coalesce(sum(allocated_quantity) filter(where status in ('confirmed','fulfilled')),0) as allocated,
      coalesce(sum(unallocated_quantity) filter(where status in ('confirmed','fulfilled')),0) as unallocated,
      round(100 * sum(allocated_volume_m3) filter(where status='confirmed') /
        nullif(sum(fleetload_private.compartment_m3(fleet_dimension_snapshot)) filter(where status='confirmed'),0),2) as volume,
      round(100 * sum(allocated_weight_kg) filter(where status='confirmed') /
        nullif(sum(max_payload_snapshot_kg) filter(where status='confirmed'),0),2) as weight
    from public.load_allocations where actor <> 'driver'
  ), shipment_counts as (
    select status,count(*) as n from public.shipments group by status
  ), qr as (
    select count(*) filter(where l.scan_result='accepted' and l.scan_type='load') as load_scans,
      count(*) filter(where l.scan_result='accepted' and l.scan_type='unload') as unload_scans,
      count(*) filter(where l.scan_result='rejected') as rejected
    from public.qr_scan_logs l where actor <> 'driver'
  ), unit_counts as (
    select count(*) as expected,
      count(*) filter(where i.loading_status='pending') as pending,
      count(*) filter(where i.loading_status in ('loaded','unloaded')) as loaded,
      count(*) filter(where i.loading_status='unloaded') as unloaded,
      count(*) filter(where a.physical_status in ('ready_for_unloading','unloading_in_progress') and i.loading_status='loaded') as pending_unloading
    from public.load_allocation_items i join public.load_allocations a on a.id=i.allocation_id
    where actor <> 'driver' and a.status='confirmed'
  ), tasks as (
    select a.id,a.allocation_code as code, a.status, a.physical_status,
      coalesce(a.fleet_dimension_snapshot->>'vehicle_name',f.vehicle_name) as vehicle,
      a.allocated_quantity as expected,
      count(i.id) filter(where i.loading_status in ('loaded','unloaded')) as loaded,
      count(i.id) filter(where i.loading_status='unloaded') as unloaded
    from public.load_allocations a join public.fleets f on f.id=a.fleet_id
    left join public.load_allocation_items i on i.allocation_id=a.id
    where actor='warehouse_staff' and a.status='confirmed' and f.is_active and f.status<>'maintenance'
      and a.physical_status in ('waiting_loading','loading_in_progress','ready_for_unloading','unloading_in_progress')
    group by a.id,f.id order by a.confirmed_at,a.id limit 12
  ), driver_trips as (
    select s.shipment_code as code,s.vehicle_name as vehicle,s.destination_name as destination,
      s.scheduled_departure_at,s.status,s.departed_at,s.arrived_at,s.completed_at,
      a.physical_status,a.allocated_quantity as expected,a.allocated_weight_kg as weight,a.allocated_volume_m3 as volume,
      (select count(*) from public.load_allocation_items i where i.allocation_id=a.id and i.loading_status in ('loaded','unloaded')) as loaded,
      l.recorded_at as last_location
    from public.shipments s left join public.load_allocations a on a.id=s.allocation_id
    left join public.shipment_latest_locations l on l.shipment_id=s.id
    where actor='driver' and s.driver_id=auth.uid()
    order by (s.status not in ('completed','cancelled')) desc,s.scheduled_departure_at desc,s.id limit 8
  ), activity as (
    select s.shipment_code as code,e.event_type as action,e.created_at as happened,'shipment' as kind
      from public.shipment_events e join public.shipments s on s.id=e.shipment_id where actor='admin'
    union all select a.allocation_code,x.action,x.happened,'allocation'
      from public.load_allocations a cross join lateral (values
        ('allocation_confirmed',a.confirmed_at),('loading_completed',a.physical_loaded_at),
        ('unloading_completed',a.physical_unloaded_at)) as x(action,happened)
      where actor='admin' and x.happened is not null
    union all select a.allocation_code,l.scan_type||'_'||l.scan_result,l.scanned_at,'qr'
      from public.qr_scan_logs l join public.load_allocations a on a.id=l.allocation_id
      where actor='warehouse_staff'
    order by happened desc,code,action limit 8
  ), trend as (
    select (scheduled_departure_at at time zone 'Asia/Jakarta')::date as day,count(*) as n
    from public.shipments where actor='admin'
    and scheduled_departure_at >= ((now() at time zone 'Asia/Jakarta')::date-6)::timestamp at time zone 'Asia/Jakarta'
    and scheduled_departure_at < ((now() at time zone 'Asia/Jakarta')::date+1)::timestamp at time zone 'Asia/Jakarta'
    group by 1
  )
  select jsonb_build_object(
    'fleet',(select coalesce(jsonb_object_agg(status,n),'{}') from fleets),
    'cargo',case when actor<>'driver' then (select to_jsonb(i) from inventory i) end,
    'allocations',case when actor<>'driver' then (select to_jsonb(a) from allocation_stats a) end,
    'shipments',(select coalesce(jsonb_object_agg(status,n),'{}') from shipment_counts),
    'qr',case when actor<>'driver' then (select to_jsonb(q)||to_jsonb(u) from qr q cross join unit_counts u) end,
    'tasks',(select coalesce(jsonb_agg(t),'[]') from tasks t),
    'trips',(select coalesce(jsonb_agg(t),'[]') from driver_trips t),
    'activity',(select coalesce(jsonb_agg(a),'[]') from activity a),
    'trend',(select jsonb_agg(jsonb_build_object('day',d.day,'n',coalesce(t.n,0)) order by d.day)
      from (select (now() at time zone 'Asia/Jakarta')::date-6+i as day from generate_series(0,6) i) d
      left join trend t using(day) where actor='admin')
  ) into result;
  return result;
end;
$$;
revoke all on function public.operations_dashboard() from public,anon;
grant execute on function public.operations_dashboard() to authenticated;

create function public.operational_report(
  p_kind text, p_from date default null,p_through date default null,
  p_status text default null,p_search text default null,p_vehicle uuid default null,
  p_offset integer default 0,p_limit integer default 25)
returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare
  start_at timestamptz := p_from::timestamp at time zone 'Asia/Jakarta';
  end_at timestamptz := (p_through+1)::timestamp at time zone 'Asia/Jakarta';
  result jsonb;
begin
  if fleetload_private.active_role() is distinct from 'admin' then
    raise exception 'Admin account required' using errcode='42501';
  end if;
  if p_kind is null or p_kind not in ('fleet','cargo','allocation','shipment')
    or coalesce(p_offset,-1)<0 or coalesce(p_limit,0) not between 1 and 1000
    or char_length(coalesce(p_search,''))>120 or p_from>p_through then
    raise exception 'Invalid report filter' using errcode='22023';
  end if;
  with source as (
    select f.id,f.created_at as stamp,f.id as vehicle,
      case when f.is_active then f.status else 'inactive' end as state,
      null::integer as qty, f.max_payload_kg as kg,f.volume_m3 as m3,
      null::numeric as capacity_kg,null::numeric as capacity_m3,
      jsonb_build_object('code',f.fleet_code,'name',f.vehicle_name,'plate',f.license_plate,
        'type',f.vehicle_type,'driver',d.full_name,'weight_pct',a.weight_utilization_percent,
        'volume_pct',a.volume_utilization_percent) as detail
    from public.fleets f left join public.fleet_driver_directory() d on d.id=f.assigned_driver_id
    left join public.load_allocations a on a.fleet_id=f.id and a.status='confirmed'
    where p_kind='fleet'
    union all
    select c.id,c.created_at,null,c.status,c.quantity,c.total_weight_kg,c.total_volume_m3,null,null,
      jsonb_build_object('code',c.cargo_code,'name',c.cargo_name,'category',c.category,
        'fragile',c.is_fragile,'stackable',c.is_stackable)
    from public.cargos c where p_kind='cargo'
    union all
    select a.id,a.created_at,a.fleet_id,a.status,a.allocated_quantity,a.allocated_weight_kg,a.allocated_volume_m3,
      a.max_payload_snapshot_kg,fleetload_private.compartment_m3(a.fleet_dimension_snapshot),
      jsonb_build_object('code',a.allocation_code,'name',a.fleet_dimension_snapshot->>'vehicle_name',
        'unallocated',a.unallocated_quantity,'weight_pct',a.weight_utilization_percent,'volume_pct',a.volume_utilization_percent)
    from public.load_allocations a where p_kind='allocation'
    union all
    select s.id,s.scheduled_departure_at,s.fleet_id,s.status,a.allocated_quantity,
      a.allocated_weight_kg,a.allocated_volume_m3,null,null,
      jsonb_build_object('code',s.shipment_code,'name',s.vehicle_name,'driver',s.driver_name,
        'origin',s.origin_name,'destination',s.destination_name,'departed',s.departed_at,
        'arrived',s.arrived_at,'completed',s.completed_at,'loaded',a.physical_loaded_at,
        'unloaded',a.physical_unloaded_at)
    from public.shipments s join public.load_allocations a on s.allocation_id=a.id where p_kind='shipment'
  ), filtered as materialized (
    select * from source where (start_at is null or stamp>=start_at) and (end_at is null or stamp<end_at)
      and (p_status is null or state=p_status) and (p_vehicle is null or vehicle=p_vehicle)
      and (nullif(btrim(p_search),'') is null or strpos(lower(detail::text),lower(btrim(p_search)))>0)
  ), counts as (
    select state,count(*) as n from filtered group by state
  ), summary as (
    select count(*) as total,coalesce(sum(qty),0) as units,coalesce(sum(kg),0) as weight,
      coalesce(sum(m3),0) as volume,
      round(100*sum(kg) filter(where state in ('confirmed','fulfilled'))/
        nullif(sum(capacity_kg) filter(where state in ('confirmed','fulfilled')),0),2) as weight_pct,
      round(100*sum(m3) filter(where state in ('confirmed','fulfilled'))/
        nullif(sum(capacity_m3) filter(where state in ('confirmed','fulfilled')),0),2) as volume_pct
    from filtered
  )
  select jsonb_build_object(
    'summary',(select to_jsonb(s) from summary s),
    'statuses',(select coalesce(jsonb_object_agg(state,n),'{}') from counts),
    'rows',(select coalesce(jsonb_agg(
        detail||jsonb_build_object('date',stamp,'status',state,'units',qty,'weight',kg,'volume',m3)
        order by stamp desc,id),'[]')
      from (select * from filtered order by stamp desc,id offset p_offset limit p_limit) r)
  ) into result;
  return result;
end;
$$;

revoke all on function public.operational_report(text,date,date,text,text,uuid,integer,integer) from public,anon;
grant execute on function public.operational_report(text,date,date,text,text,uuid,integer,integer) to authenticated;
commit;
