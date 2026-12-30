begin;

do $$
declare
  demo_admin uuid;
  demo_driver uuid;
begin
  select id into demo_admin from public.profiles
  where lower(email) = 'admin@fleetload.com' and role = 'admin' and is_active;
  select id into demo_driver from public.profiles
  where lower(email) = 'pengemudi@fleetload.com' and role = 'driver' and is_active;
  if demo_admin is null or demo_driver is null then
    raise notice 'Demo data skipped until active FleetLoad admin and driver profiles exist';
    return;
  end if;

  insert into public.fleets
    (fleet_code, vehicle_name, license_plate, vehicle_type, cargo_length_cm, cargo_width_cm,
     cargo_height_cm, max_payload_kg, status, assigned_driver_id, created_by)
  values
    ('DEMO-F01','Pickup Cikutra','ZZ 7201 FL','pickup',240,160,110,900,'available',null,demo_admin),
    ('DEMO-F02','Box Truck Pasteur','ZZ 7202 FL','box_truck',430,190,195,2500,'available',demo_driver,demo_admin),
    ('DEMO-F03','Light Duty Cibiru','ZZ 7203 FL','light_duty',490,210,220,3800,'available',null,demo_admin),
    ('DEMO-F04','Medium Duty Buahbatu','ZZ 7204 FL','medium_duty',640,230,245,7000,'maintenance',null,demo_admin),
    ('DEMO-F05','Container Gedebage','ZZ 7205 FL','container',1200,235,269,21500,'available',null,demo_admin)
  on conflict do nothing;

  insert into public.cargos
    (cargo_code, cargo_name, category, length_cm, width_cm, height_cm, weight_kg,
     quantity, is_fragile, is_stackable, allow_rotation, destination, created_by)
  values
    ('DEMO-C01','Karton tekstil','general',60,42,40,16.8,24,false,true,true,'Bandung',demo_admin),
    ('DEMO-C02','Monitor kerja','electronics',70,22,49,8.25,12,true,false,false,'Cimahi',demo_admin),
    ('DEMO-C03','Minuman kemasan','food_beverage',41,28,30,13.5,40,false,true,false,'Soreang',demo_admin),
    ('DEMO-C04','Komponen pompa','industrial',80,55,45,82,5,false,true,true,'Rancaekek',demo_admin),
    ('DEMO-C05','Vas keramik','fragile',35,35,54,7.8,9,true,false,false,'Lembang',demo_admin),
    ('DEMO-C06','Rak lipat','other',105,50,15,12.6,15,false,true,true,'Sumedang',demo_admin),
    ('DEMO-C07','Paket alat tulis','general',52,35,30,9.3,34,false,true,true,'Majalaya',demo_admin),
    ('DEMO-C08','Pemindai dokumen','electronics',52,44,40,11.9,6,true,false,false,'Dayeuhkolot',demo_admin),
    ('DEMO-C09','Kopi kemasan','food_beverage',42,40,35,14.2,20,false,true,true,'Pangalengan',demo_admin),
    ('DEMO-C10','Panel mesin','industrial',135,85,32,73,4,false,false,false,'Padalarang',demo_admin)
  on conflict do nothing;
end;
$$;

commit;


