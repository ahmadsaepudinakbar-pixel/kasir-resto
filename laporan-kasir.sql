-- Laporan kasir: kasir bisa melihat pesanan yang ia batalkan sendiri. Hanya menambah, tidak menghapus data.
-- Jalankan di Supabase > SQL Editor. Pembatalan lama (sebelum ini) tetap hanya terlihat admin.
alter table public.pesanan_batal add column if not exists oleh_id uuid;

create or replace function public.catat_batal() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into pesanan_batal(oleh, oleh_id, alasan, data)
  values (public.nama_saya(), auth.uid(), current_setting('app.alasan', true), to_jsonb(old));
  return old;
end $$;

drop policy if exists kasir_lihat_batal_saya on public.pesanan_batal;
create policy kasir_lihat_batal_saya on public.pesanan_batal for select to authenticated
  using (oleh_id = auth.uid());
