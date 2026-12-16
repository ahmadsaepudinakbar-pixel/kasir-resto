-- Jalankan sekali di Supabase > SQL Editor
alter table public.resto
  add column if not exists paket text not null default 'coba',
  add column if not exists diblokir boolean not null default false,
  add column if not exists aktif_sebelum timestamptz;

create table if not exists public.super_admin (
  user_id uuid primary key references auth.users(id) on delete cascade
);
alter table public.super_admin enable row level security; -- tanpa policy: tidak bisa dibaca dari web

-- GANTI email di bawah dengan Gmail Anda (harus sudah pernah masuk dengan Google)
insert into public.super_admin
  select id from auth.users where email = 'ahmadsaepudinakbar@gmail.com'
  on conflict do nothing;

create or replace function public.sa_cek() returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from super_admin where user_id = auth.uid()) then
    raise exception 'Akun ini bukan super admin';
  end if;
end $$;

create or replace function public.sa_daftar() returns setof jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform sa_cek();
  return query
    select to_jsonb(r) || jsonb_build_object(
      'akun', (select count(*) from staf s where s.resto_id = r.id),
      'email', (select u.email from staf s join auth.users u on u.id = s.user_id
                where s.resto_id = r.id and s.peran = 'admin' limit 1))
    from resto r order by r.aktif_sampai nulls last;
end $$;

-- aksi: perpanjang (p_bulan), blokir, buka
create or replace function public.sa_ubah(p_id text, p_aksi text, p_paket text default null, p_bulan int default 1)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform sa_cek();
  if p_aksi = 'perpanjang' then
    if p_paket is null or p_paket not in ('warung','resto','besar') or p_bulan is null or p_bulan not between 1 and 12 then
      raise exception 'Paket atau lama perpanjangan tidak sah';
    end if;
    -- Dihitung dari tanggal habis yang masih berlaku, atau dari hari ini bila sudah lewat
    update resto set
      aktif_sampai = greatest(coalesce(case when diblokir then aktif_sebelum else aktif_sampai::timestamptz end, now()), now())
                     + make_interval(months => p_bulan),
      paket = p_paket, diblokir = false, aktif_sebelum = null
    where id::text = p_id;
  elsif p_aksi = 'blokir' then
    update resto set aktif_sebelum = aktif_sampai, aktif_sampai = now() - interval '1 day', diblokir = true
    where id::text = p_id and not diblokir;
  elsif p_aksi = 'buka' then
    update resto set aktif_sampai = aktif_sebelum, aktif_sebelum = null, diblokir = false
    where id::text = p_id and diblokir;
  else
    raise exception 'Aksi tidak dikenal';
  end if;
  if not found then raise exception 'Resto tidak ditemukan atau statusnya sudah berubah'; end if;
end $$;

revoke execute on function public.sa_cek(), public.sa_daftar(), public.sa_ubah(text,text,text,int) from public, anon;
grant execute on function public.sa_daftar(), public.sa_ubah(text,text,text,int) to authenticated;
