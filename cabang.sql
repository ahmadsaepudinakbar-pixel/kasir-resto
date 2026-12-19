-- NINARESTO: satu admin bisa punya banyak cabang
-- Jalankan sekali di Supabase > SQL Editor. Fungsi resto_saya(), is_admin(), is_staf() dan semua
-- policy TIDAK diubah: cabang aktif admin = baris staf miliknya (staf.resto_id), jadi data tiap
-- cabang tetap terpisah oleh RLS yang sudah ada.
begin;

-- 1. Penanda resto pusat untuk cabang
alter table public.resto
  add column if not exists pusat_id uuid references public.resto(id) on delete set null;
create index if not exists resto_pusat_id_idx on public.resto (pusat_id);

-- 2. Daftar resto yang boleh dibuka tiap admin (staf.user_id tetap satu baris = cabang yang sedang aktif)
create table if not exists public.cabang_admin (
  user_id  uuid not null references auth.users(id) on delete cascade,
  resto_id uuid not null references public.resto(id) on delete cascade,
  dibuat   timestamptz not null default now(),
  primary key (user_id, resto_id)
);
alter table public.cabang_admin enable row level security;
drop policy if exists cabang_admin_lihat on public.cabang_admin;
create policy cabang_admin_lihat on public.cabang_admin for select using (user_id = auth.uid());
revoke all on public.cabang_admin from anon;
revoke insert, update, delete on public.cabang_admin from authenticated;

-- 3. Daftar cabang milik admin yang sedang masuk
create or replace function public.daftar_cabang()
returns table (id uuid, kode text, nama text, aktif_sampai timestamptz, diblokir boolean, pusat boolean, dipakai boolean)
language sql stable security definer set search_path to 'public' as $$
  select r.id, r.kode, r.nama, r.aktif_sampai, r.diblokir, (r.pusat_id is null), (r.id = resto_saya())
  from resto r
  where is_admin()
    and (r.id = resto_saya()
         or r.id in (select ca.resto_id from cabang_admin ca where ca.user_id = auth.uid()))
  order by (r.pusat_id is null) desc, r.dibuat
$$;

-- 4. Tambah cabang (resto baru, masa coba, tidak melewati jatuh tempo pusat)
create or replace function public.tambah_cabang(p_nama text, p_kode text)
returns text
language plpgsql security definer set search_path to 'public' as $$
declare
  v_maks int := 5;     -- batas jumlah cabang per pusat
  v_hari int := 7;     -- lama masa coba cabang baru (hari)
  v_kini public.resto; v_pusat public.resto; v_id uuid; v_sampai timestamptz;
begin
  if auth.uid() is null then raise exception 'Silakan masuk dulu'; end if;
  if not is_admin() then raise exception 'Hanya admin yang bisa menambah cabang'; end if;
  p_nama := btrim(coalesce(p_nama,'')); p_kode := lower(btrim(coalesce(p_kode,'')));
  if length(p_nama) < 3 or length(p_nama) > 60 then raise exception 'Nama cabang harus 3 sampai 60 huruf'; end if;
  if p_kode !~ '^[a-z0-9-]{3,30}$' then raise exception 'Kode resto: 3-30 huruf kecil, angka, atau tanda -'; end if;

  select * into v_kini from resto where id = resto_saya();
  select * into v_pusat from resto where id = coalesce(v_kini.pusat_id, v_kini.id);
  if v_pusat.diblokir then raise exception 'Resto pusat diblokir. Hubungi pengelola NINARESTO'; end if;
  if v_pusat.aktif_sampai is not null and v_pusat.aktif_sampai <= now() then
    raise exception 'Masa aktif resto pusat sudah habis. Perpanjang dulu sebelum menambah cabang';
  end if;
  if (select count(*) from resto where pusat_id = v_pusat.id) >= v_maks then
    raise exception 'Maksimal % cabang per resto pusat', v_maks;
  end if;

  v_sampai := now() + make_interval(days => v_hari);
  if v_pusat.aktif_sampai is not null then v_sampai := least(v_sampai, v_pusat.aktif_sampai); end if;

  insert into resto (kode, nama, hp, aktif_sampai, pusat_id)
    values (p_kode, p_nama, v_pusat.hp, v_sampai, v_pusat.id)
    on conflict (kode) do nothing returning id into v_id;
  if v_id is null then raise exception 'Kode resto sudah dipakai, pilih yang lain'; end if;

  insert into pengaturan (resto_id, kunci, nilai) values (v_id, 'nama', p_nama);
  insert into cabang_admin (user_id, resto_id)
    values (auth.uid(), v_pusat.id), (auth.uid(), v_id)
    on conflict do nothing;
  return p_kode;
end $$;

-- 5. Pindah cabang aktif
create or replace function public.pindah_cabang(p_resto uuid)
returns void
language plpgsql security definer set search_path to 'public' as $$
declare v_blok boolean;
begin
  if auth.uid() is null then raise exception 'Silakan masuk dulu'; end if;
  if not is_admin() then raise exception 'Hanya admin yang bisa pindah cabang'; end if;
  if p_resto is distinct from resto_saya()
     and not exists (select 1 from cabang_admin ca where ca.user_id = auth.uid() and ca.resto_id = p_resto) then
    raise exception 'Cabang tidak ditemukan di akun Anda';
  end if;
  select diblokir into v_blok from resto where id = p_resto;
  if not found then raise exception 'Cabang tidak ditemukan'; end if;
  if v_blok then raise exception 'Cabang ini diblokir. Hubungi pengelola NINARESTO'; end if;
  update staf set resto_id = p_resto where user_id = auth.uid();
end $$;

revoke all on function public.daftar_cabang()           from public, anon;
revoke all on function public.tambah_cabang(text, text) from public, anon;
revoke all on function public.pindah_cabang(uuid)       from public, anon;
grant execute on function public.daftar_cabang()           to authenticated;
grant execute on function public.tambah_cabang(text, text) to authenticated;
grant execute on function public.pindah_cabang(uuid)       to authenticated;

commit;
notify pgrst, 'reload schema';
