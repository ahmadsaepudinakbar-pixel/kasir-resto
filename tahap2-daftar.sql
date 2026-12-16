-- TAHAP 2: pendaftaran resto otomatis. Jalankan SETELAH tahap1-banyak-resto.sql.
begin;
alter table public.resto add column hp text;

create or replace function public.daftar_resto(p_nama text, p_kode text, p_hp text)
returns text language plpgsql security definer set search_path to 'public' as $$
declare v_id uuid; v_hari int := 7;   -- lama masa coba (hari)
begin
  if auth.uid() is null then raise exception 'Silakan masuk dengan Google dulu'; end if;
  if exists (select 1 from staf where user_id = auth.uid()) then raise exception 'Akun ini sudah terdaftar di sebuah resto'; end if;
  p_nama := btrim(coalesce(p_nama,'')); p_kode := lower(btrim(coalesce(p_kode,''))); p_hp := btrim(coalesce(p_hp,''));
  if length(p_nama) < 3 or length(p_nama) > 60 then raise exception 'Nama resto harus 3 sampai 60 huruf'; end if;
  if p_kode !~ '^[a-z0-9-]{3,30}$' then raise exception 'Kode resto: 3-30 huruf kecil, angka, atau tanda -'; end if;
  if p_hp !~ '^\+?[0-9]{9,15}$' then raise exception 'Nomor WhatsApp tidak valid'; end if;
  insert into resto (kode, nama, hp, aktif_sampai) values (p_kode, p_nama, p_hp, now() + make_interval(days => v_hari))
    on conflict (kode) do nothing returning id into v_id;
  if v_id is null then raise exception 'Kode resto sudah dipakai, pilih yang lain'; end if;
  insert into staf (user_id, resto_id, peran, nama)
    values (auth.uid(), v_id, 'admin', coalesce(auth.jwt()->'user_metadata'->>'full_name', auth.jwt()->>'email'));
  insert into pengaturan (resto_id, kunci, nilai) values (v_id, 'nama', p_nama);
  return p_kode;
end $$;

revoke execute on function public.daftar_resto(text,text,text) from public, anon;
grant execute on function public.daftar_resto(text,text,text) to authenticated;
commit;
