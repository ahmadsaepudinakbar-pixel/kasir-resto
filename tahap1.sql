-- Tahap 1: cara bayar, tutup shift, riwayat pembatalan. Hanya menambah, tidak menghapus data.
alter table public.pesanan
  add column if not exists cara_bayar text check (cara_bayar in ('tunai','qris')),
  add column if not exists dibayar_pada timestamptz,
  add column if not exists dibayar_oleh uuid,
  add column if not exists shift_id bigint;

create table if not exists public.pesanan_batal (
  id bigint generated always as identity primary key,
  waktu timestamptz not null default now(),
  oleh text, alasan text, data jsonb not null
);
create table if not exists public.tutup_shift (
  id bigint generated always as identity primary key,
  waktu timestamptz not null default now(),
  oleh_id uuid not null, kasir text,
  jumlah int not null default 0, tunai numeric not null default 0, qris numeric not null default 0,
  uang_dihitung numeric not null, selisih numeric not null default 0, catatan text
);
alter table public.pesanan_batal enable row level security;
alter table public.tutup_shift enable row level security;
drop policy if exists admin_lihat on public.pesanan_batal;
create policy admin_lihat on public.pesanan_batal for select to authenticated
  using (auth.jwt()->>'email' = 'admin@resto.asep');
drop policy if exists lihat_shift on public.tutup_shift;
create policy lihat_shift on public.tutup_shift for select to authenticated
  using (auth.jwt()->>'email' = 'admin@resto.asep' or oleh_id = auth.uid());

create or replace function public.nama_saya() returns text language sql stable as
$$ select coalesce(auth.jwt()->'app_metadata'->>'nama', auth.jwt()->>'email') $$;

create or replace function public.catat_bayar() returns trigger language plpgsql as $$
begin
  new.dibayar_pada := now(); new.dibayar_oleh := auth.uid();
  return new;
end $$;
drop trigger if exists catat_bayar on public.pesanan;
create trigger catat_bayar before update on public.pesanan
  for each row when (new.lunas and not old.lunas) execute function public.catat_bayar();

create or replace function public.catat_batal() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into pesanan_batal(oleh, alasan, data)
  values (public.nama_saya(), current_setting('app.alasan', true), to_jsonb(old));
  return old;
end $$;
drop trigger if exists catat_batal on public.pesanan;
create trigger catat_batal before delete on public.pesanan
  for each row execute function public.catat_batal();

-- security invoker: izin hapus tetap mengikuti aturan pesanan yang sudah ada
create or replace function public.batalkan_pesanan(p_id bigint, p_alasan text) returns void
language plpgsql as $$
begin
  perform set_config('app.alasan', p_alasan, true);
  delete from public.pesanan where id = p_id and not lunas;
  if not found then raise exception 'Pesanan tidak bisa dibatalkan'; end if;
end $$;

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
    qris = (select coalesce(sum(total),0) from x where cara_bayar = 'qris')
  where t.id = s.id returning * into s;
  update tutup_shift set selisih = uang_dihitung - tunai where id = s.id returning * into s;
  return s;
end $$;
revoke execute on function public.tutup_shift_saya(numeric,text) from public, anon;
grant execute on function public.tutup_shift_saya(numeric,text) to authenticated;
