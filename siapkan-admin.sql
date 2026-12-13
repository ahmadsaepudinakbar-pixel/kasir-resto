-- Jalankan sekali di Supabase > SQL Editor

-- 1. Kolom baru untuk foto dan kategori tampil
alter table menu add column if not exists foto text;
alter table menu add column if not exists grup text;

-- 2. Tempat penyimpanan foto menu (publik untuk dibaca)
insert into storage.buckets (id, name, public) values ('menu', 'menu', true)
on conflict (id) do nothing;

create policy "foto menu dibaca publik" on storage.objects
  for select using (bucket_id = 'menu');
create policy "staf unggah foto menu" on storage.objects
  for insert to authenticated with check (bucket_id = 'menu');
create policy "staf ubah foto menu" on storage.objects
  for update to authenticated using (bucket_id = 'menu');
create policy "staf hapus foto menu" on storage.objects
  for delete to authenticated using (bucket_id = 'menu');

-- 3. Staf yang sudah login boleh mengelola menu
alter table menu enable row level security;
create policy "staf kelola menu" on menu
  for all to authenticated using (true) with check (true);
-- Pelanggan (anonim) tetap perlu bisa membaca menu aktif.
-- Kalau menu belum bisa dibaca pelanggan, jalankan juga:
-- create policy "menu dibaca publik" on menu for select to anon using (aktif = true);
