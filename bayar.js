// Pembayaran paket NINARESTO lewat QRIS iPaymu. Node 18+, tanpa paket tambahan.
const http = require('http'), crypto = require('crypto');
const E = process.env;
for (const k of ['IPAYMU_VA', 'IPAYMU_KEY', 'IPAYMU_BASE', 'SUPABASE_URL', 'SUPABASE_SERVICE_KEY', 'URL_PUBLIK', 'ASAL_WEB'])
  if (!E[k]) { console.error('Isi dulu ' + k + ' di bayar.env'); process.exit(1); }
const HARGA = { warung: 75000, resto: 150000, besar: 250000 };

async function ambil(url, opsi) {
  const r = await fetch(url, { ...opsi, signal: AbortSignal.timeout(15000) });
  const t = await r.text(); let d = null;
  try { d = t ? JSON.parse(t) : null; } catch {}
  if (!r.ok) throw new Error(r.status + ' ' + t.slice(0, 300));
  return d;
}
const db = (jalur, opsi = {}) => ambil(E.SUPABASE_URL + '/rest/v1/' + jalur, {
  ...opsi,
  headers: { apikey: E.SUPABASE_SERVICE_KEY, 'Content-Type': 'application/json',
    ...(E.SUPABASE_SERVICE_KEY.startsWith('eyJ') && { Authorization: 'Bearer ' + E.SUPABASE_SERVICE_KEY }), ...opsi.headers },
});
async function ipaymu(jalur, isi) {
  const body = JSON.stringify(isi);
  const hash = crypto.createHash('sha256').update(body).digest('hex');
  const signature = crypto.createHmac('sha256', E.IPAYMU_KEY).update(`POST:${E.IPAYMU_VA}:${hash}:${E.IPAYMU_KEY}`).digest('hex');
  const d = await ambil(E.IPAYMU_BASE + jalur, { method: 'POST', body, headers: {
    'Content-Type': 'application/json', va: E.IPAYMU_VA, signature,
    timestamp: new Date().toISOString().replace(/\D/g, '').slice(0, 14) } });
  if (d?.Status !== 200) throw new Error('iPaymu: ' + d?.Message);
  return d.Data;
}
// Akun yang sedang masuk harus admin sebuah resto
async function adminResto(req) {
  const token = (req.headers.authorization || '').replace(/^Bearer /, '');
  if (!token) return null;
  let user;
  try { user = await ambil(E.SUPABASE_URL + '/auth/v1/user', { headers: { apikey: E.SUPABASE_SERVICE_KEY, Authorization: 'Bearer ' + token } }); }
  catch { return null; }
  const [s] = await db(`staf?user_id=eq.${user.id}&peran=eq.admin&select=resto_id,resto:resto_id(nama,hp,aktif_sampai,diblokir,pusat_id)`);
  return s ? { ...s, email: user.email } : null;
}
// Satu-satunya jalan menjadi lunas: ditanyakan langsung ke iPaymu, bukan percaya kiriman orang
async function periksa(b) {
  if (b.status === 'lunas' || !b.trx_id) return b.status;
  const t = await ipaymu('/api/v2/transaction', { transactionId: b.trx_id });
  const cocok = String(t.TransactionId) === b.trx_id && (!t.ReferenceId || t.ReferenceId === b.ref) && Number(t.Amount) >= b.jumlah;
  if (!cocok || ![1, 6].includes(Number(t.Status))) return b.status;
  await db('rpc/bayar_lunas', { method: 'POST', body: JSON.stringify({ p_ref: b.ref }) });
  return 'lunas';
}
const cari = async (ref) => (await db('langganan_bayar?ref=eq.' + encodeURIComponent(ref)))[0];
const kirimQr = (b) => ({ ref: b.ref, jumlah: b.jumlah, qr: b.qr, gambar: b.gambar });

async function buat(saya, isi) {
  const paket = String(isi.paket), bulan = Number(isi.bulan), r = saya.resto;
  if (!Object.hasOwn(HARGA, paket) || ![1, 3, 6, 12].includes(bulan)) return [400, { error: 'Paket tidak sah.' }];
  if (r.diblokir) return [403, { error: 'Resto sedang diblokir. Hubungi admin.' }];
  if (!r.aktif_sampai) return [400, { error: 'Resto ini tanpa batas waktu, tidak perlu membayar.' }];
  if (r.pusat_id) { // paket cabang tidak boleh lebih tinggi dari pusat
    const [p] = await db(`resto?id=eq.${r.pusat_id}&select=paket,aktif_sampai`);
    if (p?.aktif_sampai && HARGA[paket] > (HARGA[p.paket] || 0))
      return [400, { error: 'Paket cabang tidak boleh lebih tinggi dari paket pusat. Aktifkan atau naikkan paket pusat dulu.' }];
  }
  // QR yang masih segar dipakai lagi supaya tidak menumpuk transaksi
  const sejak = new Date(Date.now() - 4 * 60000).toISOString();
  const [lama] = await db(`langganan_bayar?resto_id=eq.${saya.resto_id}&paket=eq.${paket}&bulan=eq.${bulan}&status=eq.menunggu&qr=not.is.null&dibuat=gt.${sejak}&order=dibuat.desc&limit=1`);
  if (lama) return [200, kirimQr(lama)];
  const ref = 'NR-' + crypto.randomBytes(12).toString('hex'), jumlah = HARGA[paket] * (bulan === 12 ? 10 : bulan) * (r.pusat_id ? 0.8 : 1); // cabang diskon 20%
  await db('langganan_bayar', { method: 'POST', body: JSON.stringify({ ref, resto_id: saya.resto_id, paket, bulan, jumlah }) });
  const d = await ipaymu('/api/v2/payment/direct', {
    name: r.nama, phone: r.hp || '082114541041', email: saya.email, amount: jumlah, referenceId: ref,
    notifyUrl: E.URL_PUBLIK + '/bayar/notif', paymentMethod: 'qris', paymentChannel: 'mpm',
    feeDirection: 'MERCHANT', comments: `NINARESTO ${paket} ${bulan} bulan`,
  });
  const ubah = { trx_id: String(d.TransactionId), qr: d.QrString || d.PaymentNo || null, gambar: d.QrImage || d.Url || null };
  await db('langganan_bayar?ref=eq.' + ref, { method: 'PATCH', body: JSON.stringify(ubah) });
  return [200, kirimQr({ ref, jumlah, ...ubah })];
}

http.createServer(async (req, res) => {
  const balas = (kode, d) => {
    res.writeHead(kode, { 'Content-Type': 'application/json', 'Access-Control-Allow-Origin': E.ASAL_WEB,
      'Access-Control-Allow-Headers': 'authorization, content-type' });
    res.end(JSON.stringify(d));
  };
  try {
    if (req.method === 'OPTIONS') return balas(200, {});
    const url = new URL(req.url, 'http://x');
    let mentah = '';
    for await (const c of req) { mentah += c; if (mentah.length > 20000) return balas(413, {}); }
    let isi = {};
    try { isi = (req.headers['content-type'] || '').includes('json') ? JSON.parse(mentah || '{}') : Object.fromEntries(new URLSearchParams(mentah)); }
    catch { return balas(400, { error: 'Data tidak terbaca.' }); }

    if (req.method === 'POST' && url.pathname === '/bayar/notif') {
      const ref = isi.reference_id || isi.referenceId;
      const b = ref && await cari(ref);
      if (b) await periksa(b); // gagal = balas 500, iPaymu mengulang
      return balas(200, { ok: true });
    }
    const saya = await adminResto(req);
    if (!saya) return balas(401, { error: 'Silakan masuk sebagai admin resto.' });
    if (req.method === 'POST' && url.pathname === '/bayar/qris') return balas(...await buat(saya, isi));
    if (req.method === 'GET' && url.pathname === '/bayar/status') {
      const b = await cari(url.searchParams.get('ref') || '');
      if (!b || b.resto_id !== saya.resto_id) return balas(404, { error: 'Tagihan tidak ditemukan.' });
      return balas(200, { status: await periksa(b) });
    }
    balas(404, { error: 'Tidak ada.' });
  } catch (e) {
    console.error(new Date().toISOString(), e.message);
    balas(500, { error: 'Pembayaran sedang bermasalah. Coba lagi atau pesan lewat WhatsApp.' });
  }
}).listen(Number(E.PORT || 8787), '127.0.0.1');
