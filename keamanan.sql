-- Keamanan Kasir Resto. Jalankan di Supabase > SQL Editor. Tidak menghapus data.
begin;

-- Siapa yang dianggap staf / admin (app_metadata tidak bisa diubah oleh pengguna)
create or replace function public.is_admin() returns boolean language sql stable as
$$ select coalesce(auth.jwt()->>'email' = 'admin@resto.asep', false) $$;

create or replace function public.is_staf() returns boolean language sql stable as
$$ select coalesce(
     auth.jwt()->>'email' in ('admin@resto.asep','kasir@resto.asep','makanan@resto.asep',
                              'minuman@resto.asep','pelayan@resto.asep')
     or auth.jwt()->'app_metadata'->>'staf' = 'true', false) $$;

-- Hapus semua aturan lama di tabel inti, supaya tidak ada celah yang tertinggal
do $$
declare p record;
begin
  for p in select policyname, tablename from pg_policies
           where schemaname = 'public'
             and tablename in ('menu','pesanan','biaya','pengaturan','panggilan') loop
    execute format('drop policy %I on public.%I', p.policyname, p.tablename);
  end loop;
end $$;

alter table public.menu       enable row level security;
alter table public.pesanan    enable row level security;
alter table public.biaya      enable row level security;
alter table public.pengaturan enable row level security;
alter table public.panggilan  enable row level security;

-- Menu, biaya, pengaturan: pelanggan membaca, hanya admin mengubah
create policy baca_menu_umum on public.menu for select to anon using (aktif);
create policy baca_menu_staf on public.menu for select to authenticated using (aktif or public.is_staf());
create policy admin_menu on public.menu for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

create policy baca_biaya_umum on public.biaya for select to anon using (aktif);
create policy baca_biaya_staf on public.biaya for select to authenticated using (aktif or public.is_staf());
create policy admin_biaya on public.biaya for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

create policy baca_pengaturan on public.pengaturan for select to anon, authenticated using (true);
create policy admin_pengaturan on public.pengaturan for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Pesanan dan panggilan: hanya staf
create policy staf_pesanan on public.pesanan for all to authenticated
  using (public.is_staf()) with check (public.is_staf());
create policy staf_panggilan on public.panggilan for all to authenticated
  using (public.is_staf()) with check (public.is_staf());

-- Foto menu / logo: hanya admin yang boleh unggah, ubah, hapus
drop policy if exists "staf unggah foto menu" on storage.objects;
drop policy if exists "staf ubah foto menu" on storage.objects;
drop policy if exists "staf hapus foto menu" on storage.objects;
drop policy if exists admin_unggah_foto on storage.objects;
drop policy if exists admin_ubah_foto on storage.objects;
drop policy if exists admin_hapus_foto on storage.objects;
create policy admin_unggah_foto on storage.objects for insert to authenticated
  with check (bucket_id = 'menu' and public.is_admin());
create policy admin_ubah_foto on storage.objects for update to authenticated
  using (bucket_id = 'menu' and public.is_admin());
create policy admin_hapus_foto on storage.objects for delete to authenticated
  using (bucket_id = 'menu' and public.is_admin());

commit;

-- Hasil akhir: periksa daftar aturan
select tablename, policyname, cmd, roles from pg_policies
where schemaname in ('public','storage') order by 1, 2;
