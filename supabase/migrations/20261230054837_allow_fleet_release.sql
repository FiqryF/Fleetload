begin;

create or replace function fleetload_private.validate_fleet()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  check_driver boolean;
begin
  if tg_op = 'INSERT' then
    check_driver := new.assigned_driver_id is not null;
  else
    if (old.status = 'in_use' and (
          not new.is_active or old.assigned_driver_id is distinct from new.assigned_driver_id or new.status = 'maintenance'
        )) or (old.status = 'maintenance' and new.status = 'in_use') then
      raise exception 'Invalid fleet status or assignment transition' using errcode = '23514';
    end if;
    -- Allow an existing vehicle to be released when its driver profile was
    -- deactivated separately. New assignments and dispatch still require an active driver.
    check_driver := new.assigned_driver_id is not null and (
      new.assigned_driver_id is distinct from old.assigned_driver_id or
      (new.status = 'in_use' and old.status <> 'in_use')
    );
  end if;
  if check_driver and not exists (
    select 1 from public.profiles
    where id = new.assigned_driver_id and role = 'driver' and is_active
    for share
  ) then
    raise exception 'Assigned driver must be active' using errcode = '23514';
  end if;
  return new;
end;
$$;

commit;

