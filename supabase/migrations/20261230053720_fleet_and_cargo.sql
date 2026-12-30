begin;

create schema if not exists fleetload_private;
revoke all on schema fleetload_private from public;
grant usage on schema fleetload_private to authenticated;

create function fleetload_private.active_role()
returns public.fleetload_role language sql stable set search_path = ''
as $$
  select role from public.profiles
  where id = (select auth.uid()) and is_active;
$$;
revoke all on function fleetload_private.active_role() from public;
grant execute on function fleetload_private.active_role() to authenticated;

create table public.fleets (
  id uuid primary key default gen_random_uuid(),
  fleet_code text not null check (fleet_code ~ '^[A-Z0-9][A-Z0-9-]{1,23}$'),
  vehicle_name text not null check (char_length(btrim(vehicle_name)) between 1 and 100),
  license_plate text not null check (license_plate ~ '^[A-Z0-9]+( [A-Z0-9]+)*$' and char_length(license_plate) between 2 and 20),
  vehicle_type text not null check (vehicle_type in ('pickup','box_truck','light_duty','medium_duty','heavy_duty','container')),
  cargo_length_cm numeric(8,2) not null check (cargo_length_cm between 0.01 and 3000),
  cargo_width_cm numeric(8,2) not null check (cargo_width_cm between 0.01 and 600),
  cargo_height_cm numeric(8,2) not null check (cargo_height_cm between 0.01 and 600),
  max_payload_kg numeric(10,2) not null check (max_payload_kg between 0.01 and 100000),
  volume_m3 numeric generated always as (cargo_length_cm * cargo_width_cm * cargo_height_cm / 1000000) stored,
  assigned_driver_id uuid references public.profiles(id) on delete restrict,
  status text not null default 'available' check (status in ('available','in_use','maintenance')),
  is_active boolean not null default true,
  created_by uuid not null default auth.uid() references public.profiles(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint fleets_fleet_code_key unique (fleet_code),
  constraint fleets_license_plate_key unique (license_plate),
  constraint fleets_valid_in_use check (status <> 'in_use' or (is_active and assigned_driver_id is not null))
);

create unique index fleets_plate_spacing_unique on public.fleets ((replace(license_plate, ' ', '')));
create index fleets_driver_idx on public.fleets (assigned_driver_id);
create index fleets_creator_idx on public.fleets (created_by);

create table public.cargos (
  id uuid primary key default gen_random_uuid(),
  cargo_code text not null check (cargo_code ~ '^[A-Z0-9][A-Z0-9-]{1,23}$'),
  cargo_name text not null check (char_length(btrim(cargo_name)) between 1 and 100),
  description text not null default '' check (char_length(description) <= 500),
  category text not null check (category in ('general','electronics','food_beverage','industrial','fragile','other')),
  length_cm numeric(8,2) not null check (length_cm between 0.01 and 3000),
  width_cm numeric(8,2) not null check (width_cm between 0.01 and 600),
  height_cm numeric(8,2) not null check (height_cm between 0.01 and 600),
  weight_kg numeric(10,2) not null check (weight_kg between 0.01 and 100000),
  quantity integer not null check (quantity between 1 and 100000),
  unit_volume_m3 numeric generated always as (length_cm * width_cm * height_cm / 1000000) stored,
  total_volume_m3 numeric generated always as (length_cm * width_cm * height_cm * quantity / 1000000) stored,
  total_weight_kg numeric generated always as (weight_kg * quantity) stored,
  is_fragile boolean not null default false,
  is_stackable boolean not null default true,
  allow_rotation boolean not null default true,
  destination text not null check (char_length(btrim(destination)) between 1 and 160),
  status text not null default 'pending' check (status in ('pending','allocated','loaded','in_transit','unloaded','delivered')),
  created_by uuid not null default auth.uid() references public.profiles(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint cargos_cargo_code_key unique (cargo_code)
);

create index cargos_creator_idx on public.cargos (created_by);
create index cargos_status_idx on public.cargos (status);

create function fleetload_private.validate_fleet()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' then
    if (old.status = 'in_use' and (
          not new.is_active or old.assigned_driver_id is distinct from new.assigned_driver_id or new.status = 'maintenance'
        )) or (old.status = 'maintenance' and new.status = 'in_use') then
      raise exception 'Invalid fleet status or assignment transition' using errcode = '23514';
    end if;
  end if;
  if new.assigned_driver_id is not null and not exists (
    select 1 from public.profiles
    where id = new.assigned_driver_id and role = 'driver' and is_active
    for share
  ) then
    raise exception 'Assigned driver must be active' using errcode = '23514';
  end if;
  return new;
end;
$$;
revoke all on function fleetload_private.validate_fleet() from public;

create trigger fleets_validate before insert or update on public.fleets
for each row execute function fleetload_private.validate_fleet();
create trigger fleets_timestamp before update on public.fleets
for each row execute function public.set_profile_updated_at();
create trigger cargos_timestamp before update on public.cargos
for each row execute function public.set_profile_updated_at();

alter table public.fleets enable row level security;
alter table public.cargos enable row level security;
revoke all on public.fleets, public.cargos from public, anon, authenticated;
grant select on public.fleets, public.cargos to authenticated;
grant insert (fleet_code, vehicle_name, license_plate, vehicle_type, cargo_length_cm, cargo_width_cm,
    cargo_height_cm, max_payload_kg, assigned_driver_id, status),
  update (fleet_code, vehicle_name, license_plate, vehicle_type, cargo_length_cm, cargo_width_cm,
    cargo_height_cm, max_payload_kg, assigned_driver_id, status, is_active)
  on public.fleets to authenticated;
grant insert (cargo_code, cargo_name, description, category, length_cm, width_cm, height_cm,
    weight_kg, quantity, is_fragile, is_stackable, allow_rotation, destination),
  update (cargo_code, cargo_name, description, category, length_cm, width_cm, height_cm,
    weight_kg, quantity, is_fragile, is_stackable, allow_rotation, destination),
  delete on public.cargos to authenticated;

create policy fleets_read on public.fleets for select to authenticated using (
  (select fleetload_private.active_role()) = 'admin' or
  (is_active and ((select fleetload_private.active_role()) = 'warehouse_staff' or
    ((select fleetload_private.active_role()) = 'driver' and assigned_driver_id = (select auth.uid()))))
);
create policy fleets_create on public.fleets for insert to authenticated with check (
  (select fleetload_private.active_role()) = 'admin' and created_by = (select auth.uid()) and is_active
);
create policy fleets_edit on public.fleets for update to authenticated
using ((select fleetload_private.active_role()) = 'admin')
with check ((select fleetload_private.active_role()) = 'admin');

create policy cargos_read on public.cargos for select to authenticated
using ((select fleetload_private.active_role()) in ('admin','warehouse_staff'));
create policy cargos_create on public.cargos for insert to authenticated with check (
  (select fleetload_private.active_role()) in ('admin','warehouse_staff')
  and status = 'pending' and created_by = (select auth.uid())
);
create policy cargos_edit on public.cargos for update to authenticated
using ((select fleetload_private.active_role()) in ('admin','warehouse_staff') and status = 'pending')
with check ((select fleetload_private.active_role()) in ('admin','warehouse_staff') and status = 'pending');
create policy cargos_remove_pending on public.cargos for delete to authenticated
using ((select fleetload_private.active_role()) = 'admin' and status = 'pending');

-- Expose only the names and IDs needed by the selector and visible fleet details.
create function fleetload_private.visible_fleet_drivers()
returns table (id uuid, full_name text, is_active boolean)
language sql stable security definer set search_path = ''
as $$
  with caller as (
    select p.role from public.profiles p where p.id = (select auth.uid()) and p.is_active
  )
  select p.id, p.full_name, p.is_active from public.profiles p, caller
  where p.role = 'driver' and (
    (caller.role = 'admin' and (p.is_active or exists (
      select 1 from public.fleets f where f.assigned_driver_id = p.id
    ))) or
    (caller.role = 'warehouse_staff' and exists (
      select 1 from public.fleets f where f.assigned_driver_id = p.id and f.is_active
    )) or
    (caller.role = 'driver' and p.id = (select auth.uid()))
  ) order by p.full_name, p.id;
$$;
revoke all on function fleetload_private.visible_fleet_drivers() from public;
grant execute on function fleetload_private.visible_fleet_drivers() to authenticated;

create function public.fleet_driver_directory()
returns table (id uuid, full_name text, is_active boolean)
language sql stable set search_path = ''
as $$ select * from fleetload_private.visible_fleet_drivers(); $$;
revoke all on function public.fleet_driver_directory() from public, anon;
grant execute on function public.fleet_driver_directory() to authenticated;

commit;

