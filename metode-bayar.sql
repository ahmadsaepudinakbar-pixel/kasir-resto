-- Jalankan sekali di Supabase > SQL Editor
-- 1) Kolom untuk menyimpan metode pembayaran pilihan pelanggan
alter table pesanan add column if not exists metode text not null default 'kasir';

-- 2) Fungsi yang dipanggil HP pelanggan untuk mencatat / mengganti metode
--    (hanya selama pesanan belum lunas, dan harus cocok meja + nama)
create or replace function atur_metode(p_id bigint, p_meja text, p_nama text, p_metode text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if p_metode not in ('kasir', 'qr') then
    raise exception 'Metode tidak dikenal';
  end if;
  update pesanan
     set metode = p_metode
   where id = p_id
     and meja::text = p_meja
     and nama = p_nama
     and not coalesce(lunas, false);
end;
$$;

grant execute on function atur_metode(bigint, text, text, text) to anon, authenticated;
