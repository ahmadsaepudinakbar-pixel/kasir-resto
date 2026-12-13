-- Jalankan sekali di Supabase > SQL Editor
-- Mengubah pesanan = membatalkan pesanan lama lalu membuat pesanan baru lewat buat_pesanan
-- (satu transaksi: kalau pembuatan pesanan baru gagal, pesanan lama tidak terhapus).
-- Hanya boleh bila pesanan belum dibayar, dapur belum mengerjakan, dan pengaturan = "bayar dulu".
create or replace function ubah_pesanan(p_id bigint, p_meja text, p_nama text, p_items jsonb)
returns bigint
language plpgsql
security definer
set search_path = public
as $$
declare
  lama pesanan%rowtype;
  v_bayar text;
  baru bigint;
begin
  select * into lama from pesanan where id = p_id for update;
  if not found then
    raise exception 'Pesanan tidak ditemukan';
  end if;
  if lama.meja::text <> p_meja or lama.nama <> p_nama then
    raise exception 'Data pesanan tidak cocok';
  end if;
  select nilai into v_bayar from pengaturan where kunci = 'bayar';
  if coalesce(lama.lunas, false)
     or coalesce(lama.makanan_selesai, false)
     or coalesce(lama.minuman_selesai, false)
     or coalesce(v_bayar, 'belakangan') <> 'dulu' then
    raise exception 'Pesanan sudah diproses, tidak bisa diubah';
  end if;

  delete from pesanan where id = p_id;
  baru := buat_pesanan(p_meja, p_nama, p_items);
  return baru;
end;
$$;

grant execute on function ubah_pesanan(bigint, text, text, jsonb) to anon, authenticated;
