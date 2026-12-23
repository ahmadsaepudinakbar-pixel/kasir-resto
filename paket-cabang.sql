-- Paket cabang tidak boleh lebih tinggi dari paket pusat
create or replace function public.cek_paket_cabang() returns trigger
language plpgsql security definer set search_path to 'public' as $$
declare v_paket text; v_sampai timestamptz;
  urut constant text[] := array['warung','resto','besar'];
begin
  if new.pusat_id is null or new.paket = 'coba' or new.paket is not distinct from old.paket then return new; end if;
  select paket, aktif_sampai into v_paket, v_sampai from resto where id = new.pusat_id;
  if v_sampai is null then return new; end if; -- pusat tanpa batas waktu
  if array_position(urut, new.paket) > coalesce(array_position(urut, v_paket), 0) then
    raise exception 'Paket cabang tidak boleh lebih tinggi dari paket pusat. Naikkan paket pusat dulu';
  end if;
  return new;
end $$;

drop trigger if exists paket_cabang on public.resto;
create trigger paket_cabang before update of paket on public.resto
  for each row execute function public.cek_paket_cabang();
