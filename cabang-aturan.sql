-- Cabang: Kedai 20, Cafe 50, Resto 100, coba gratis 1. Masa coba 10 hari, hanya 1 cabang coba sekaligus.
create or replace function public.tambah_cabang(p_nama text, p_kode text)
returns text
language plpgsql security definer set search_path to 'public' as $$
declare
  v_maks int;          -- batas cabang, mengikuti paket pusat
  v_hari int := 10;     -- lama masa coba cabang baru (hari)
  v_kini public.resto; v_pusat public.resto; v_id uuid; v_sampai timestamptz;
begin
  if auth.uid() is null then raise exception 'Silakan masuk dulu'; end if;
  if not is_admin() then raise exception 'Hanya admin yang bisa menambah cabang'; end if;
  p_nama := btrim(coalesce(p_nama,'')); p_kode := lower(btrim(coalesce(p_kode,'')));
  if length(p_nama) < 3 or length(p_nama) > 60 then raise exception 'Nama cabang harus 3 sampai 60 huruf'; end if;
  if p_kode !~ '^[a-z0-9-]{3,30}$' then raise exception 'Kode resto: 3-30 huruf kecil, angka, atau tanda -'; end if;

  select * into v_kini from resto where id = resto_saya();
  select * into v_pusat from resto where id = coalesce(v_kini.pusat_id, v_kini.id) for update;
  if v_pusat.diblokir then raise exception 'Resto pusat diblokir. Hubungi pengelola NINARESTO'; end if;
  if v_pusat.aktif_sampai is not null and v_pusat.aktif_sampai <= now() then
    raise exception 'Masa aktif resto pusat sudah habis. Perpanjang dulu sebelum menambah cabang';
  end if;
  v_maks := case when v_pusat.aktif_sampai is null then 100
    else case v_pusat.paket when 'warung' then 20 when 'resto' then 50 when 'besar' then 100 else 1 end end;
  if exists (select 1 from resto where pusat_id = v_pusat.id and paket = 'coba' and aktif_sampai > now()) then
    raise exception 'Masih ada cabang yang sedang coba gratis. Aktifkan paketnya dulu sebelum menambah cabang lagi';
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
