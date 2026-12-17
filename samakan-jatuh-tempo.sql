-- Jalankan sekali di Supabase > SQL Editor, setelah superadmin.sql. Aman dijalankan ulang.
-- Menyamakan masa aktif cabang dengan resto pusat (hanya super admin).
create or replace function public.sa_samakan(p_id text, p_pusat text, p_paket text)
returns void language plpgsql security definer set search_path = public as $$
declare c public.resto; p public.resto;
begin
  perform sa_cek();
  if p_paket is null or p_paket not in ('warung','resto','besar') then raise exception 'Paket tidak sah'; end if;
  select * into c from resto where id::text = p_id for update;
  if not found then raise exception 'Resto cabang tidak ditemukan'; end if;
  select * into p from resto where kode = lower(btrim(p_pusat));
  if not found then raise exception 'Kode resto pusat tidak ditemukan'; end if;
  if p.id = c.id then raise exception 'Pusat dan cabang tidak boleh resto yang sama'; end if;
  if c.diblokir or p.diblokir then raise exception 'Buka blokir dulu'; end if;
  if p.aktif_sampai is null or p.aktif_sampai <= now() then raise exception 'Masa aktif pusat habis atau tanpa batas'; end if;
  if c.aktif_sampai is null or c.aktif_sampai >= p.aktif_sampai then
    raise exception 'Masa aktif cabang sudah sama atau lebih panjang dari pusat';
  end if;
  update resto set aktif_sampai = p.aktif_sampai, paket = p_paket where id = c.id;
end $$;
revoke execute on function public.sa_samakan(text,text,text) from public, anon;
grant execute on function public.sa_samakan(text,text,text) to authenticated;
