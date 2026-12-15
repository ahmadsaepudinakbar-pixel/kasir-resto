-- Absensi staf: selfie + lokasi. Hanya menambah, tidak menghapus data. Jalankan di Supabase > SQL Editor.
create or replace function public.adalah_admin() returns boolean language sql stable as
$$ select coalesce(auth.jwt()->>'email' = 'admin@resto.asep' or auth.jwt()->'app_metadata'->>'peran' = 'admin', false) $$;

create table if not exists public.lokasi_absen (
  id int primary key default 1 check (id = 1),
  lat double precision not null, lng double precision not null, radius int not null default 100
);
alter table public.lokasi_absen enable row level security;

create table if not exists public.absensi (
  id bigint generated always as identity primary key,
  oleh_id uuid not null, nama text, peran text,
  masuk timestamptz not null default now(), pulang timestamptz,
  foto_masuk text, foto_pulang text,
  lat_masuk double precision, lng_masuk double precision, jarak_masuk int,
  lat_pulang double precision, lng_pulang double precision, jarak_pulang int,
  catatan text
);
create index if not exists absensi_oleh_masuk on public.absensi (oleh_id, masuk desc);
alter table public.absensi enable row level security;
drop policy if exists absensi_lihat on public.absensi;
create policy absensi_lihat on public.absensi for select to authenticated
  using (oleh_id = auth.uid() or public.adalah_admin());

-- Foto selfie: bucket privat, staf hanya boleh mengunggah ke folder miliknya; admin boleh melihat semua
insert into storage.buckets (id, name, public) values ('absensi', 'absensi', false) on conflict (id) do nothing;
drop policy if exists absensi_unggah on storage.objects;
create policy absensi_unggah on storage.objects for insert to authenticated
  with check (bucket_id = 'absensi' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists absensi_lihat_foto on storage.objects;
create policy absensi_lihat_foto on storage.objects for select to authenticated
  using (bucket_id = 'absensi' and ((storage.foldername(name))[1] = auth.uid()::text or public.adalah_admin()));

create or replace function public.info_lokasi_absen() returns table(lat double precision, lng double precision, radius int)
language sql stable security definer set search_path = public as $$ select lat, lng, radius from lokasi_absen where id = 1 $$;

create or replace function public.atur_lokasi_absen(p_lat double precision, p_lng double precision, p_radius int)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.adalah_admin() then raise exception 'Hanya admin yang bisa mengatur lokasi'; end if;
  insert into lokasi_absen(id, lat, lng, radius) values (1, p_lat, p_lng, greatest(20, least(coalesce(p_radius,100), 2000)))
  on conflict (id) do update set lat = excluded.lat, lng = excluded.lng, radius = excluded.radius;
end $$;

-- Absen dicatat di server: jam dari server, jarak dihitung ulang, di luar radius ditolak
create or replace function public.absen(p_jenis text, p_lat double precision, p_lng double precision, p_foto text)
returns public.absensi language plpgsql security definer set search_path = public as $$
declare l lokasi_absen; j int; r absensi;
begin
  if auth.uid() is null then raise exception 'Silakan masuk dulu'; end if;
  if p_jenis not in ('masuk','pulang') then raise exception 'Jenis absen tidak dikenal'; end if;
  if p_foto is null or p_foto not like auth.uid()::text || '/%' then raise exception 'Foto selfie wajib'; end if;
  select * into l from lokasi_absen where id = 1;
  if not found then raise exception 'Lokasi resto belum diatur admin'; end if;
  j := round(2*6371000*asin(least(1, sqrt(power(sin(radians(l.lat-p_lat)/2),2)
       + cos(radians(p_lat))*cos(radians(l.lat))*power(sin(radians(l.lng-p_lng)/2),2)))))::int;
  if j > l.radius then raise exception 'Anda berjarak sekitar % m dari resto (maksimal % m)', j, l.radius; end if;
  select * into r from absensi where oleh_id = auth.uid() and pulang is null and masuk > now() - interval '16 hours'
    order by masuk desc limit 1;
  if p_jenis = 'masuk' then
    if found then raise exception 'Anda sudah absen masuk'; end if;
    insert into absensi(oleh_id, nama, peran, foto_masuk, lat_masuk, lng_masuk, jarak_masuk)
    values (auth.uid(), public.nama_saya(), coalesce(auth.jwt()->'app_metadata'->>'peran', split_part(auth.jwt()->>'email','@',1)), p_foto, p_lat, p_lng, j)
    returning * into r;
  else
    if not found then raise exception 'Anda belum absen masuk'; end if;
    update absensi set pulang = now(), foto_pulang = p_foto, lat_pulang = p_lat, lng_pulang = p_lng, jarak_pulang = j
    where id = r.id returning * into r;
  end if;
  return r;
end $$;

create or replace function public.koreksi_pulang(p_id bigint, p_pulang timestamptz)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.adalah_admin() then raise exception 'Hanya admin yang bisa mengoreksi'; end if;
  update absensi set pulang = p_pulang, catatan = coalesce(catatan || ' | ', '') || 'Jam pulang dikoreksi admin'
  where id = p_id and p_pulang > masuk;
  if not found then raise exception 'Jam pulang harus setelah jam masuk'; end if;
end $$;

revoke execute on function public.info_lokasi_absen(), public.atur_lokasi_absen(double precision,double precision,int),
  public.absen(text,double precision,double precision,text), public.koreksi_pulang(bigint,timestamptz) from public, anon;
grant execute on function public.info_lokasi_absen(), public.atur_lokasi_absen(double precision,double precision,int),
  public.absen(text,double precision,double precision,text), public.koreksi_pulang(bigint,timestamptz) to authenticated;

-- Saklar absensi dari panel admin: absensi staf, selfie, dan lokasi bisa dihidupkan/dimatikan sendiri-sendiri.
-- Jalankan SETELAH absensi.sql. Aman dijalankan ulang. Tidak menghapus data.
create table if not exists public.absen_opsi (
  id int primary key default 1 check (id = 1),
  aktif boolean not null default true, selfie boolean not null default true, lokasi boolean not null default true
);
alter table public.absen_opsi enable row level security;

create or replace function public.info_opsi_absen() returns table(aktif boolean, selfie boolean, lokasi boolean)
language sql stable security definer set search_path = public as $$
  select coalesce(o.aktif, true), coalesce(o.selfie, true), coalesce(o.lokasi, true)
  from (select 1) d left join absen_opsi o on o.id = 1 $$;

create or replace function public.atur_opsi_absen(p_aktif boolean, p_selfie boolean, p_lokasi boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.adalah_admin() then raise exception 'Hanya admin yang bisa mengubah pengaturan absensi'; end if;
  insert into absen_opsi(id, aktif, selfie, lokasi) values (1, p_aktif, p_selfie, p_lokasi)
  on conflict (id) do update set aktif = excluded.aktif, selfie = excluded.selfie, lokasi = excluded.lokasi;
end $$;

create or replace function public.absen(p_jenis text, p_lat double precision, p_lng double precision, p_foto text)
returns public.absensi language plpgsql security definer set search_path = public as $$
declare l lokasi_absen; o record; j int; r absensi;
begin
  if auth.uid() is null then raise exception 'Silakan masuk dulu'; end if;
  if p_jenis not in ('masuk','pulang') then raise exception 'Jenis absen tidak dikenal'; end if;
  select * into o from public.info_opsi_absen();
  if not o.aktif then raise exception 'Absensi sedang dinonaktifkan admin'; end if;
  if o.selfie and (p_foto is null or p_foto not like auth.uid()::text || '/%') then raise exception 'Foto selfie wajib'; end if;
  if not o.selfie then p_foto := null; end if;
  if o.lokasi then
    if p_lat is null or p_lng is null then raise exception 'Lokasi wajib'; end if;
    select * into l from lokasi_absen where id = 1;
    if not found then raise exception 'Lokasi resto belum diatur admin'; end if;
    j := round(2*6371000*asin(least(1, sqrt(power(sin(radians(l.lat-p_lat)/2),2)
         + cos(radians(p_lat))*cos(radians(l.lat))*power(sin(radians(l.lng-p_lng)/2),2)))))::int;
    if j > l.radius then raise exception 'Anda berjarak sekitar % m dari resto (maksimal % m)', j, l.radius; end if;
  else
    p_lat := null; p_lng := null;
  end if;
  select * into r from absensi where oleh_id = auth.uid() and pulang is null and masuk > now() - interval '16 hours'
    order by masuk desc limit 1;
  if p_jenis = 'masuk' then
    if found then raise exception 'Anda sudah absen masuk'; end if;
    insert into absensi(oleh_id, nama, peran, foto_masuk, lat_masuk, lng_masuk, jarak_masuk)
    values (auth.uid(), public.nama_saya(), coalesce(auth.jwt()->'app_metadata'->>'peran', split_part(auth.jwt()->>'email','@',1)), p_foto, p_lat, p_lng, j)
    returning * into r;
  else
    if not found then raise exception 'Anda belum absen masuk'; end if;
    update absensi set pulang = now(), foto_pulang = p_foto, lat_pulang = p_lat, lng_pulang = p_lng, jarak_pulang = j
    where id = r.id returning * into r;
  end if;
  return r;
end $$;

revoke execute on function public.info_opsi_absen(), public.atur_opsi_absen(boolean,boolean,boolean) from public, anon;
grant execute on function public.info_opsi_absen(), public.atur_opsi_absen(boolean,boolean,boolean) to authenticated;
