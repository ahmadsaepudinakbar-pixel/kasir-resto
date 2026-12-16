-- TAHAP 1: banyak resto. Jalankan SEKALI di SQL Editor Supabase.
-- PERHATIAN: halaman aplikasi yang lama (menu QR, upload foto, tema) baru jalan lagi setelah tahap 3.
begin;

create table public.resto (
  id uuid primary key default gen_random_uuid(),
  kode text not null unique check (kode ~ '^[a-z0-9-]{3,30}$'),
  nama text not null,
  paket text not null default 'coba',
  aktif_sampai timestamptz,               -- kosong = tanpa batas
  dibuat timestamptz not null default now()
);
alter table public.resto enable row level security;

alter table public.staf
  add column resto_id uuid references public.resto(id) on delete cascade,
  add column peran text check (peran in ('admin','kasir','makanan','minuman','pelayan')),
  add column nama text;

-- ===== Fungsi identitas (sumbernya tabel staf, bukan alamat email) =====
create or replace function public.resto_saya() returns uuid
language sql stable security definer set search_path to 'public' as
$$ select resto_id from staf where user_id = auth.uid() $$;

create or replace function public.peran_saya() returns text
language sql stable security definer set search_path to 'public' as
$$ select peran from staf where user_id = auth.uid() $$;

-- Data yang sudah ada dijadikan resto pertama
insert into public.resto (kode, nama, paket)
select 'utama', coalesce((select nullif(nilai,'') from public.pengaturan where kunci='nama'), 'Resto Utama'), 'pemilik';

insert into public.staf (user_id, resto_id, peran, nama)
select u.id, (select id from public.resto where kode='utama'),
       case when u.email like '%@staf.resto.asep' then u.raw_app_meta_data->>'peran'
            else split_part(u.email,'@',1) end,
       u.raw_app_meta_data->>'nama'
from auth.users u
where u.email in ('admin@resto.asep','kasir@resto.asep','makanan@resto.asep','minuman@resto.asep','pelayan@resto.asep')
   or (u.email like '%@staf.resto.asep' and u.raw_app_meta_data->>'peran' in ('admin','kasir','makanan','minuman','pelayan'))
on conflict (user_id) do update set resto_id=excluded.resto_id, peran=excluded.peran, nama=excluded.nama;

-- ===== resto_id di semua tabel data =====
do $$
declare t text; r uuid := (select id from public.resto where kode='utama');
begin
  foreach t in array array['menu','biaya','pengaturan','pesanan','panggilan','pesanan_batal',
                           'tutup_shift','absensi','lokasi_absen','absen_opsi'] loop
    execute format('alter table public.%I add column resto_id uuid references public.resto(id) on delete cascade', t);
    execute format('update public.%I set resto_id = %L', t, r);
    execute format('alter table public.%I alter column resto_id set default public.resto_saya(), alter column resto_id set not null', t);
    execute format('create index on public.%I (resto_id)', t);
  end loop;
end $$;

alter table public.pengaturan drop constraint pengaturan_pkey, add primary key (resto_id, kunci);
alter table public.lokasi_absen drop constraint lokasi_absen_pkey, add primary key (resto_id, id);
alter table public.absen_opsi drop constraint absen_opsi_pkey, add primary key (resto_id, id);

create or replace function public.is_staf() returns boolean
language sql stable security definer set search_path to 'public' as
$$ select exists (select 1 from staf where user_id = auth.uid() and peran is not null) $$;
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path to 'public' as
$$ select coalesce(public.peran_saya() = 'admin', false) $$;
create or replace function public.adalah_admin() returns boolean
language sql stable security definer set search_path to 'public' as
$$ select public.is_admin() $$;
create or replace function public.nama_saya() returns text
language sql stable security definer set search_path to 'public' as
$$ select coalesce((select nama from staf where user_id = auth.uid()), auth.jwt()->>'email') $$;

-- Dari kode resto (pengunjung) atau dari akun yang masuk (staf)
create or replace function public.cari_resto(p_kode text) returns uuid
language sql stable security definer set search_path to 'public' as
$$ select case when p_kode is null then public.resto_saya()
               else (select id from resto where kode = lower(btrim(p_kode))) end $$;

-- ===== Aturan akses =====
do $$
declare p record;
begin
  for p in select schemaname, tablename, policyname from pg_policies
           where schemaname='public' or (schemaname='storage' and tablename='objects') loop
    execute format('drop policy %I on %I.%I', p.policyname, p.schemaname, p.tablename);
  end loop;
end $$;

create policy resto_lihat on public.resto for select to authenticated using (id = public.resto_saya());
create policy staf_lihat on public.staf for select to authenticated
  using (user_id = auth.uid() or (resto_id = public.resto_saya() and public.is_admin()));

create policy menu_baca on public.menu for select to authenticated using (resto_id = public.resto_saya());
create policy menu_admin on public.menu for all to authenticated
  using (resto_id = public.resto_saya() and public.is_admin())
  with check (resto_id = public.resto_saya() and public.is_admin());
create policy biaya_baca on public.biaya for select to authenticated using (resto_id = public.resto_saya());
create policy biaya_admin on public.biaya for all to authenticated
  using (resto_id = public.resto_saya() and public.is_admin())
  with check (resto_id = public.resto_saya() and public.is_admin());
create policy pengaturan_baca on public.pengaturan for select to authenticated using (resto_id = public.resto_saya());
create policy pengaturan_admin on public.pengaturan for all to authenticated
  using (resto_id = public.resto_saya() and public.is_admin())
  with check (resto_id = public.resto_saya() and public.is_admin());

create policy pesanan_staf on public.pesanan for all to authenticated
  using (resto_id = public.resto_saya() and public.is_staf())
  with check (resto_id = public.resto_saya() and public.is_staf());
create policy panggilan_staf on public.panggilan for all to authenticated
  using (resto_id = public.resto_saya() and public.is_staf())
  with check (resto_id = public.resto_saya() and public.is_staf());

create policy batal_lihat on public.pesanan_batal for select to authenticated
  using (resto_id = public.resto_saya() and (oleh_id = auth.uid() or public.is_admin()));
create policy shift_lihat on public.tutup_shift for select to authenticated
  using (resto_id = public.resto_saya() and (oleh_id = auth.uid() or public.is_admin()));
create policy absensi_lihat on public.absensi for select to authenticated
  using (resto_id = public.resto_saya() and (oleh_id = auth.uid() or public.is_admin()));

-- Foto menu/logo disimpan di folder <id resto>/...
create policy foto_menu_baca on storage.objects for select using (bucket_id='menu');
create policy foto_menu_unggah on storage.objects for insert to authenticated
  with check (bucket_id='menu' and public.is_admin() and (storage.foldername(name))[1] = public.resto_saya()::text);
create policy foto_menu_ubah on storage.objects for update to authenticated
  using (bucket_id='menu' and public.is_admin() and (storage.foldername(name))[1] = public.resto_saya()::text);
create policy foto_menu_hapus on storage.objects for delete to authenticated
  using (bucket_id='menu' and public.is_admin() and (storage.foldername(name))[1] = public.resto_saya()::text);
create policy absensi_unggah on storage.objects for insert to authenticated
  with check (bucket_id='absensi' and (storage.foldername(name))[1] = auth.uid()::text);
create policy absensi_lihat_foto on storage.objects for select to authenticated
  using (bucket_id='absensi' and ((storage.foldername(name))[1] = auth.uid()::text
    or (public.is_admin() and exists (select 1 from public.staf s
        where s.user_id::text = (storage.foldername(name))[1] and s.resto_id = public.resto_saya()))));

-- ===== Fungsi aplikasi =====
create or replace function public.data_publik(p_resto text) returns jsonb
language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('kode', r.kode, 'nama', r.nama,
    'menu', coalesce((select jsonb_agg(to_jsonb(m) - 'resto_id' order by m.kategori, m.id) from menu m where m.resto_id=r.id and m.aktif), '[]'),
    'biaya', coalesce((select jsonb_agg(to_jsonb(b) - 'resto_id' order by b.id) from biaya b where b.resto_id=r.id and b.aktif), '[]'),
    'pengaturan', coalesce((select jsonb_object_agg(kunci, nilai) from pengaturan p where p.resto_id=r.id), '{}'))
  from resto r where r.kode = lower(btrim(p_resto)) $$;

drop function public.stok_sisa();
create function public.stok_sisa(p_resto text default null) returns table(id integer, sisa integer)
language sql stable security definer set search_path to 'public' as $$
  select m.id, case when m.stok_harian is null then null
                    else greatest(m.stok_harian - coalesce(t.terjual,0), 0)::int end
  from menu m
  left join (select (i->>'id')::int as id, sum((i->>'qty')::int) as terjual
             from pesanan p, jsonb_array_elements(p.items) i
             where p.resto_id = public.cari_resto(p_resto)
               and p.dibuat >= (date_trunc('day', now() at time zone 'Asia/Jakarta') at time zone 'Asia/Jakarta')
             group by 1) t on t.id = m.id
  where m.resto_id = public.cari_resto(p_resto) $$;

drop function public.buat_pesanan(text,text,jsonb);
create function public.buat_pesanan(p_meja text, p_nama text, p_items jsonb, p_resto text default null)
returns bigint language plpgsql security definer set search_path to 'public' as $$
declare
  v_items jsonb := '[]'; v_total integer; v_sub integer := 0; v_biaya jsonb;
  v_makan boolean := false; v_minum boolean := false; v_id bigint;
  e record; k record; tn record; r public.resto;
  m public.menu; tp jsonb; v_tops jsonb; v_harga integer; v_qty integer; v_sisa integer;
begin
  select * into r from resto where id = cari_resto(p_resto);
  if not found then raise exception 'Resto tidak ditemukan'; end if;
  if r.aktif_sampai is not null and r.aktif_sampai < now() then raise exception 'Masa aktif resto sudah habis'; end if;
  p_meja := btrim(coalesce(p_meja,'')); p_nama := btrim(coalesce(p_nama,''));
  if p_meja = '' or length(p_meja) > 10 then raise exception 'Nomor meja tidak valid'; end if;
  if p_nama = '' or length(p_nama) > 60 then raise exception 'Nama pemesan tidak valid'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) = 0 or jsonb_array_length(p_items) > 50 then
    raise exception 'Pesanan kosong';
  end if;
  perform pg_advisory_xact_lock(hashtext(r.id::text));
  for e in select value from jsonb_array_elements(p_items) loop
    select * into m from menu where id = (e.value->>'id')::int and aktif and resto_id = r.id;
    if not found then raise exception 'Ada menu yang tidak tersedia'; end if;
    v_qty := least(greatest(coalesce((e.value->>'qty')::int,1),1),50);
    v_tops := '[]'; v_harga := m.harga;
    for tn in select distinct x from jsonb_array_elements_text(coalesce(e.value->'top','[]')) x loop
      select t.value into tp from jsonb_array_elements(m.topping) t where t.value->>'nama' = tn.x limit 1;
      if tp is null then raise exception 'Topping % tidak tersedia untuk %', tn.x, m.nama; end if;
      v_tops := v_tops || jsonb_build_array(jsonb_build_object('nama', tp->>'nama', 'harga', (tp->>'harga')::int));
      v_harga := v_harga + (tp->>'harga')::int;
    end loop;
    v_items := v_items || jsonb_build_array(jsonb_build_object(
      'id', m.id, 'nama', m.nama, 'harga', v_harga, 'dasar', m.harga, 'kategori', m.kategori,
      'qty', v_qty, 'top', v_tops, 'cat', left(btrim(coalesce(e.value->>'cat','')),100)));
    v_sub := v_sub + v_harga * v_qty;
    if m.kategori = 'makanan' then v_makan := true; else v_minum := true; end if;
  end loop;
  for k in select (i->>'id')::int as id, min(i->>'nama') as nama, sum((i->>'qty')::int)::int as q
           from jsonb_array_elements(v_items) i group by 1 loop
    select s.sisa into v_sisa from stok_sisa(r.kode) s where s.id = k.id;
    if v_sisa is not null and k.q > v_sisa then
      raise exception '%', case when v_sisa = 0 then k.nama || ' sudah habis'
                                else k.nama || ' tinggal ' || v_sisa || ' porsi' end;
    end if;
  end loop;
  select coalesce(jsonb_agg(jsonb_build_object('nama', b.nama,
           'jumlah', case when b.jenis='persen' then round(v_sub*b.nilai/100.0)::int else b.nilai end) order by b.id), '[]')
    into v_biaya from biaya b where b.aktif and b.resto_id = r.id;
  v_total := v_sub + coalesce((select sum((x->>'jumlah')::int) from jsonb_array_elements(v_biaya) x), 0);
  insert into pesanan (resto_id, meja, nama, items, biaya, total, makanan_selesai, minuman_selesai)
  values (r.id, p_meja, p_nama, v_items, v_biaya, v_total, not v_makan, not v_minum)
  returning id into v_id;
  return v_id;
end $$;

create or replace function public.ubah_pesanan(p_id bigint, p_meja text, p_nama text, p_items jsonb)
returns bigint language plpgsql security definer set search_path to 'public' as $$
declare lama pesanan%rowtype; v_bayar text;
begin
  select * into lama from pesanan where id = p_id for update;
  if not found then raise exception 'Pesanan tidak ditemukan'; end if;
  if lama.meja <> p_meja or lama.nama <> p_nama then raise exception 'Data pesanan tidak cocok'; end if;
  select nilai into v_bayar from pengaturan where kunci='bayar' and resto_id = lama.resto_id;
  if coalesce(lama.lunas,false) or lama.mulai_masak is not null or coalesce(lama.makanan_selesai,false)
     or coalesce(lama.minuman_selesai,false) or coalesce(v_bayar,'belakangan') <> 'dulu' then
    raise exception 'Pesanan sudah diproses, tidak bisa diubah';
  end if;
  delete from pesanan where id = p_id;
  return buat_pesanan(p_meja, p_nama, p_items, (select kode from resto where id = lama.resto_id));
end $$;

create or replace function public.status_pesanan(p_id bigint, p_meja text)
returns text language plpgsql stable security definer set search_path to 'public' as $$
declare o public.pesanan; dulu boolean;
begin
  select * into o from pesanan where id = p_id and meja = btrim(coalesce(p_meja,''));
  if not found then return 'tidak_ada'; end if;
  select coalesce((select nilai='dulu' from pengaturan where kunci='bayar' and resto_id=o.resto_id), false) into dulu;
  if dulu and not o.lunas then return 'bayar'; end if;
  if o.makanan_selesai and o.minuman_selesai then return 'siap'; end if;
  if o.mulai_masak is not null then return 'dimasak'; end if;
  return 'diterima';
end $$;

drop function public.panggil_pelayan(text);
create function public.panggil_pelayan(p_meja text, p_resto text default null)
returns void language plpgsql security definer set search_path to 'public' as $$
declare v_resto uuid := cari_resto(p_resto);
begin
  p_meja := btrim(coalesce(p_meja,''));
  if v_resto is null then raise exception 'Resto tidak ditemukan'; end if;
  if p_meja = '' or length(p_meja) > 10 then raise exception 'Nomor meja tidak valid'; end if;
  if exists (select 1 from panggilan where resto_id=v_resto and meja=p_meja and not selesai
             and dibuat > now() - interval '1 minute') then return; end if;
  insert into panggilan (resto_id, meja) values (v_resto, p_meja);
end $$;

create or replace function public.catat_batal() returns trigger
language plpgsql security definer set search_path to 'public' as $$
begin
  -- jangan mencatat kalau restonya sendiri sedang dihapus
  if exists (select 1 from resto where id = old.resto_id) then
    insert into pesanan_batal(resto_id, oleh, oleh_id, alasan, data)
    values (old.resto_id, public.nama_saya(), auth.uid(), current_setting('app.alasan', true), to_jsonb(old));
  end if;
  return old;
end $$;

create or replace function public.tutup_shift_saya(p_uang numeric, p_catatan text)
returns public.tutup_shift language plpgsql security definer set search_path to 'public' as $$
declare s public.tutup_shift; v_resto uuid := resto_saya();
begin
  if not coalesce(peran_saya() in ('kasir','admin'), false) then raise exception 'Hanya kasir yang bisa menutup shift'; end if;
  insert into tutup_shift(resto_id, oleh_id, kasir, uang_dihitung, catatan)
  values (v_resto, auth.uid(), nama_saya(), p_uang, p_catatan) returning * into s;
  with x as (update pesanan set shift_id = s.id
             where resto_id=v_resto and dibayar_oleh=auth.uid() and lunas and shift_id is null
             returning total, cara_bayar)
  update tutup_shift t set
    jumlah = (select count(*) from x),
    tunai = (select coalesce(sum(total),0) from x where cara_bayar is distinct from 'qris'),
    qris = (select coalesce(sum(total),0) from x where cara_bayar='qris'),
    belum_bayar = (select count(*) from pesanan where resto_id=v_resto and not lunas),
    belum_bayar_total = (select coalesce(sum(total),0) from pesanan where resto_id=v_resto and not lunas)
  where t.id = s.id returning * into s;
  update tutup_shift set selisih = uang_dihitung - tunai where id = s.id returning * into s;
  return s;
end $$;

create or replace function public.waktu_shift_terakhir() returns timestamptz
language sql stable security definer set search_path to 'public' as
$$ select max(waktu) from tutup_shift where resto_id = public.resto_saya() $$;

create or replace function public.info_lokasi_absen() returns table(lat double precision, lng double precision, radius integer)
language sql stable security definer set search_path to 'public' as
$$ select lat, lng, radius from lokasi_absen where resto_id = public.resto_saya() and id = 1 $$;

create or replace function public.info_opsi_absen() returns table(aktif boolean, selfie boolean, lokasi boolean)
language sql stable security definer set search_path to 'public' as
$$ select coalesce(o.aktif,true), coalesce(o.selfie,true), coalesce(o.lokasi,true)
   from (select 1) d left join absen_opsi o on o.id = 1 and o.resto_id = public.resto_saya() $$;

create or replace function public.atur_lokasi_absen(p_lat double precision, p_lng double precision, p_radius integer)
returns void language plpgsql security definer set search_path to 'public' as $$
begin
  if not is_admin() then raise exception 'Hanya admin yang bisa mengatur lokasi'; end if;
  insert into lokasi_absen(resto_id,id,lat,lng,radius)
  values (resto_saya(),1,p_lat,p_lng,greatest(20,least(coalesce(p_radius,100),2000)))
  on conflict (resto_id,id) do update set lat=excluded.lat, lng=excluded.lng, radius=excluded.radius;
end $$;

create or replace function public.atur_opsi_absen(p_aktif boolean, p_selfie boolean, p_lokasi boolean)
returns void language plpgsql security definer set search_path to 'public' as $$
begin
  if not is_admin() then raise exception 'Hanya admin yang bisa mengubah pengaturan absensi'; end if;
  insert into absen_opsi(resto_id,id,aktif,selfie,lokasi) values (resto_saya(),1,p_aktif,p_selfie,p_lokasi)
  on conflict (resto_id,id) do update set aktif=excluded.aktif, selfie=excluded.selfie, lokasi=excluded.lokasi;
end $$;

create or replace function public.koreksi_pulang(p_id bigint, p_pulang timestamptz)
returns void language plpgsql security definer set search_path to 'public' as $$
begin
  if not is_admin() then raise exception 'Hanya admin yang bisa mengoreksi'; end if;
  update absensi set pulang=p_pulang, catatan=coalesce(catatan || ' | ','') || 'Jam pulang dikoreksi admin'
  where id=p_id and resto_id=resto_saya() and p_pulang > masuk;
  if not found then raise exception 'Jam pulang harus setelah jam masuk'; end if;
end $$;

create or replace function public.absen(p_jenis text, p_lat double precision, p_lng double precision, p_foto text)
returns public.absensi language plpgsql security definer set search_path to 'public' as $$
declare l lokasi_absen; o record; j int; r absensi;
begin
  if resto_saya() is null then raise exception 'Silakan masuk dulu'; end if;
  if p_jenis not in ('masuk','pulang') then raise exception 'Jenis absen tidak dikenal'; end if;
  select * into o from info_opsi_absen();
  if not o.aktif then raise exception 'Absensi sedang dinonaktifkan admin'; end if;
  if o.selfie and (p_foto is null or p_foto not like auth.uid()::text || '/%') then raise exception 'Foto selfie wajib'; end if;
  if not o.selfie then p_foto := null; end if;
  if o.lokasi then
    if p_lat is null or p_lng is null then raise exception 'Lokasi wajib'; end if;
    select * into l from lokasi_absen where resto_id=resto_saya() and id=1;
    if not found then raise exception 'Lokasi resto belum diatur admin'; end if;
    j := round(2*6371000*asin(least(1, sqrt(power(sin(radians(l.lat-p_lat)/2),2)
         + cos(radians(p_lat))*cos(radians(l.lat))*power(sin(radians(l.lng-p_lng)/2),2)))))::int;
    if j > l.radius then raise exception 'Anda berjarak sekitar % m dari resto (maksimal % m)', j, l.radius; end if;
  else p_lat := null; p_lng := null;
  end if;
  select * into r from absensi where oleh_id=auth.uid() and pulang is null and masuk > now() - interval '16 hours'
    order by masuk desc limit 1;
  if p_jenis='masuk' then
    if found then raise exception 'Anda sudah absen masuk'; end if;
    insert into absensi(resto_id, oleh_id, nama, peran, foto_masuk, lat_masuk, lng_masuk, jarak_masuk)
    values (resto_saya(), auth.uid(), nama_saya(), peran_saya(), p_foto, p_lat, p_lng, j) returning * into r;
  else
    if not found then raise exception 'Anda belum absen masuk'; end if;
    update absensi set pulang=now(), foto_pulang=p_foto, lat_pulang=p_lat, lng_pulang=p_lng, jarak_pulang=j
    where id=r.id returning * into r;
  end if;
  return r;
end $$;

grant execute on function public.data_publik(text), public.stok_sisa(text),
  public.buat_pesanan(text,text,jsonb,text), public.panggil_pelayan(text,text) to anon, authenticated;

commit;
