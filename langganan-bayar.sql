-- Jalankan sekali di Supabase > SQL Editor, setelah superadmin.sql. Aman dijalankan ulang.
create table if not exists public.langganan_bayar (
  ref text primary key,
  resto_id uuid not null references public.resto(id) on delete cascade,
  paket text not null check (paket in ('warung','resto','besar')),
  bulan int not null check (bulan between 1 and 12),
  jumlah int not null,
  trx_id text, qr text, gambar text,
  status text not null default 'menunggu',
  dibuat timestamptz not null default now(),
  dibayar timestamptz
);
alter table public.langganan_bayar enable row level security; -- tanpa policy: hanya server

-- Menandai lunas dan memperpanjang, hanya sekali per tagihan
create or replace function public.bayar_lunas(p_ref text) returns void
language plpgsql security definer set search_path = public as $$
declare b public.langganan_bayar;
begin
  update langganan_bayar set status = 'lunas', dibayar = now()
    where ref = p_ref and status = 'menunggu' returning * into b;
  if not found then return; end if;
  update resto set
    aktif_sampai = case when diblokir then aktif_sampai
                        else greatest(aktif_sampai, now()) + make_interval(months => b.bulan) end,
    aktif_sebelum = case when diblokir then greatest(aktif_sebelum, now()) + make_interval(months => b.bulan)
                         else aktif_sebelum end,
    paket = b.paket
  where id = b.resto_id and (aktif_sampai is not null or diblokir);
end $$;
revoke execute on function public.bayar_lunas(text) from public, anon, authenticated;
grant execute on function public.bayar_lunas(text) to service_role;
