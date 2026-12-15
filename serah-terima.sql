-- Serah terima shift: catat pesanan belum bayar saat tutup kasir + penanda di daftar Belum Bayar.
-- Hanya menambah / mengganti fungsi, tidak menghapus data. Jalankan di Supabase > SQL Editor.
alter table public.tutup_shift
  add column if not exists belum_bayar int not null default 0,
  add column if not exists belum_bayar_total numeric not null default 0;

create or replace function public.waktu_shift_terakhir() returns timestamptz
language sql stable security definer set search_path = public as
$$ select max(waktu) from tutup_shift $$;
revoke execute on function public.waktu_shift_terakhir() from public, anon;
grant execute on function public.waktu_shift_terakhir() to authenticated;

create or replace function public.tutup_shift_saya(p_uang numeric, p_catatan text)
returns public.tutup_shift language plpgsql security definer set search_path = public as $$
declare s public.tutup_shift;
begin
  if not coalesce(auth.jwt()->'app_metadata'->>'peran' = 'kasir'
     or auth.jwt()->>'email' in ('kasir@resto.asep','admin@resto.asep'), false) then
    raise exception 'Hanya kasir yang bisa menutup shift';
  end if;
  insert into tutup_shift(oleh_id, kasir, uang_dihitung, catatan)
  values (auth.uid(), public.nama_saya(), p_uang, p_catatan) returning * into s;
  with x as (
    update pesanan set shift_id = s.id
    where dibayar_oleh = auth.uid() and lunas and shift_id is null
    returning total, cara_bayar
  )
  update tutup_shift t set
    jumlah = (select count(*) from x),
    tunai = (select coalesce(sum(total),0) from x where cara_bayar is distinct from 'qris'),
    qris = (select coalesce(sum(total),0) from x where cara_bayar = 'qris'),
    belum_bayar = (select count(*) from pesanan where not lunas),
    belum_bayar_total = (select coalesce(sum(total),0) from pesanan where not lunas)
  where t.id = s.id returning * into s;
  update tutup_shift set selisih = uang_dihitung - tunai where id = s.id returning * into s;
  return s;
end $$;
revoke execute on function public.tutup_shift_saya(numeric,text) from public, anon;
grant execute on function public.tutup_shift_saya(numeric,text) to authenticated;
