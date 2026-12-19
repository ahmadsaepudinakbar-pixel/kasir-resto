-- Membatalkan fitur cabang. Resto cabang yang sudah dibuat TIDAK dihapus (hapus manual bila perlu);
-- kolom resto.pusat_id dibiarkan agar riwayatnya tetap ada.
begin;
-- kembalikan setiap admin ke resto pusatnya
update public.staf s set resto_id = r.pusat_id
from public.resto r
where r.id = s.resto_id and r.pusat_id is not null and s.peran = 'admin';
drop function if exists public.tambah_cabang(text, text);
drop function if exists public.pindah_cabang(uuid);
drop function if exists public.daftar_cabang();
drop table if exists public.cabang_admin;
commit;
notify pgrst, 'reload schema';
