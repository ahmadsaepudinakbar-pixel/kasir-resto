-- Jalankan sekali di Supabase > SQL Editor. Aman dijalankan ulang.
-- Berisi 3 hal: kolom "diambil", kolom + fungsi metode pembayaran, dan fungsi ubah pesanan.

-- 1) Penanda pesanan yang sudah diambil pelanggan (tombol "Sudah diambil" di layar kasir)
alter table pesanan add column if not exists diambil boolean not null default false;

-- 2) Metode pembayaran pilihan pelanggan (tampil sebagai lencana di layar kasir)
alter table pesanan add column if not exists metode text not null default 'kasir';

drop function if exists atur_metode(bigint, text, text, text);
create function atur_metode(p_id bigint, p_meja text, p_nama text, p_metode text)
returns boolean            -- true = tersimpan, false = pesanan sudah lunas / tidak cocok
language plpgsql
security definer
set search_path = public
as $$
declare n int;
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
  get diagnostics n = row_count;
  return n > 0;
end;
$$;
grant execute on function atur_metode(bigint, text, text, text) to anon, authenticated;

-- 3) Ubah pesanan = batalkan pesanan lama + buat pesanan baru lewat buat_pesanan
--    (satu transaksi: kalau pesanan baru gagal, pesanan lama tidak terhapus).
--    Hanya boleh bila belum dibayar, belum dimasak/selesai, dan pengaturan = "bayar dulu".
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
     or lama.mulai_masak is not null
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
