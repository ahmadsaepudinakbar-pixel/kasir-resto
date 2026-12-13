import { createClient } from 'npm:@supabase/supabase-js@2';
const ADMIN = 'admin@resto.asep';
const PERAN = ['kasir', 'makanan', 'minuman', 'pelayan'];
const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};
const balas = (d: unknown) => Response.json(d, { headers: cors });

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
  const token = req.headers.get('Authorization')?.replace('Bearer ', '') ?? '';
  const { data: { user } } = await db.auth.getUser(token);
  if (user?.email !== ADMIN) return balas({ error: 'Hanya admin yang boleh mengelola staf.' });

  const b = await req.json();
  if (b.aksi === 'tambah') {
    const nama = String(b.nama ?? '').trim();
    const slug = nama.toLowerCase().replace(/[^a-z0-9]/g, '');
    if (!slug || !PERAN.includes(b.peran) || String(b.sandi ?? '').length < 6)
      return balas({ error: 'Data tidak valid.' });
    const { error } = await db.auth.admin.createUser({
      email: slug + '@staf.resto.asep', password: b.sandi, email_confirm: true,
      app_metadata: { staf: true, peran: b.peran, nama, shift: b.shift },
    });
    return balas(error ? { error: error.message } : { ok: true });
  }
  if (b.aksi === 'hapus') {
    const { data } = await db.auth.admin.getUserById(b.id);
    if (!data.user?.app_metadata.staf) return balas({ error: 'Bukan akun staf.' });
    const { error } = await db.auth.admin.deleteUser(b.id);
    return balas(error ? { error: error.message } : { ok: true });
  }
  const { data, error } = await db.auth.admin.listUsers({ perPage: 1000 });
  if (error) return balas({ error: error.message });
  return balas({ staf: data.users.filter((u) => u.app_metadata.staf)
    .map((u) => ({ id: u.id, ...u.app_metadata })) });
});
