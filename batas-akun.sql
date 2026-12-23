-- Batas akun per resto: Kedai 2, Cafe 5, Resto 20, coba gratis 5. Resto tanpa batas waktu tidak dibatasi.
create or replace function public.batas_akun_resto() returns trigger
language plpgsql security definer set search_path to 'public' as $$
declare v_paket text; v_sampai timestamptz; v_batas int; v_ada int;
begin
  select paket, aktif_sampai into v_paket, v_sampai from resto where id = new.resto_id for update;
  if v_sampai is null then return new; end if;
  v_batas := case v_paket when 'warung' then 2 when 'besar' then 20 else 5 end;
  select count(*) into v_ada from staf where resto_id = new.resto_id and user_id <> new.user_id;
  if v_ada >= v_batas then
    raise exception 'Batas akun paket ini % akun. Naikkan paket untuk menambah.', v_batas;
  end if;
  return new;
end $$;

drop trigger if exists batas_akun on public.staf;
create trigger batas_akun before insert on public.staf
  for each row execute function public.batas_akun_resto();
