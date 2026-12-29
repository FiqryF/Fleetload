begin;

create type public.fleetload_role as enum ('admin', 'warehouse_staff', 'driver');

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name text not null check (char_length(btrim(full_name)) between 1 and 100),
  email text not null check (btrim(email) <> ''),
  role public.fleetload_role not null,
  is_active boolean not null default false,
  phone text check (char_length(phone) <= 32),
  avatar_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index profiles_email_unique on public.profiles (lower(email));

create function public.set_profile_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := statement_timestamp();
  return new;
end;
$$;

revoke execute on function public.set_profile_updated_at() from public, anon, authenticated;

create trigger profiles_updated_at
before update on public.profiles
for each row execute function public.set_profile_updated_at();

create function public.sync_profile_email()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.profiles set email = new.email where id = new.id;
  return new;
end;
$$;

revoke execute on function public.sync_profile_email() from public, anon, authenticated;

create trigger fleetload_profile_email_update
after update of email on auth.users
for each row when (old.email is distinct from new.email)
execute function public.sync_profile_email();

alter table public.profiles enable row level security;
revoke all on table public.profiles from public, anon, authenticated;
grant select on table public.profiles to authenticated;
grant update (full_name, phone) on table public.profiles to authenticated;
grant select, insert, update, delete on table public.profiles to service_role;

create policy profiles_read_own
on public.profiles for select to authenticated
using ((select auth.uid()) = id);

create policy profiles_update_own_active
on public.profiles for update to authenticated
using ((select auth.uid()) = id and is_active)
with check ((select auth.uid()) = id and is_active);

commit;
