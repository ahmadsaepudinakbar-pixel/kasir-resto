-- Jalankan sekali di Supabase > SQL Editor. Aman dijalankan ulang.
-- bayar = 'belakangan' (pesanan langsung diproses) atau 'dulu' (diproses setelah dibayar)

-- Pengaturan pembayaran (waktu bayar + foto QR) ---------------------------------
create table if not exists public.pengaturan (
  kunci text primary key,
  nilai text not null default ''
);
insert into public.pengaturan (kunci, nilai) values ('bayar', 'belakangan'), ('qris', '')
on conflict (kunci) do nothing;

alter table public.pengaturan enable row level security;
drop policy if exists "pengaturan dibaca pelanggan" on public.pengaturan;
create policy "pengaturan dibaca pelanggan" on public.pengaturan
  for select to anon using (true);
drop policy if exists "staf kelola pengaturan" on public.pengaturan;
create policy "staf kelola pengaturan" on public.pengaturan
  for all to authenticated using (true) with check (true);
