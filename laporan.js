// Laporan penjualan (admin): per hari, minggu, bulan, atau tanggal pilihan
(() => {
  const el = $('lap');
  const ymd = d => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  const tgl = d => d.toLocaleDateString('id-ID', { day: 'numeric', month: 'short' });
  const cara = o => (o.cara_bayar || (o.metode === 'qr' ? 'qris' : 'tunai')) === 'qris' ? 'QRIS' : 'Tunai';
  let data = [], urut = 0;

  el.innerHTML = `<div class="card">
    <p style="display:flex;flex-wrap:wrap;gap:8px"><button class="pill" data-r="hari">Hari ini</button><button class="pill" data-r="minggu">Minggu ini</button><button class="pill" data-r="bulan">Bulan ini</button></p>
    <p style="display:flex;flex-wrap:wrap;gap:8px;align-items:center;margin-top:10px"><input type="date" id="lDari" class="pill" aria-label="Dari tanggal"> sampai <input type="date" id="lSampai" class="pill" aria-label="Sampai tanggal"><button class="pill" id="lTampil">Tampilkan</button><button class="pill" id="lUnduh">⬇ Unduh Excel (CSV)</button></p>
    <p id="lInfo" class="mute" style="margin-top:8px"></p></div>
    <div id="lIsi" class="left"></div>`;

  const tabel = (judul, kepala, baris) => `<div class="card"><h2>${judul}</h2><div class="scroll"><table><thead><tr>${kepala.map(k => `<th>${k}</th>`).join('')}</tr></thead><tbody>${baris.map(b => `<tr>${b.map(x => `<td>${x}</td>`).join('')}</tr>`).join('') || `<tr><td colspan="${kepala.length}">Belum ada penjualan.</td></tr>`}</tbody></table></div></div>`;

  async function muat() {
    const no = ++urut, a = new Date($('lDari').value + 'T00:00'), b = new Date($('lSampai').value + 'T00:00');
    data = []; $('lIsi').innerHTML = ''; $('lUnduh').disabled = true;
    if (!(a <= b)) return $('lInfo').textContent = 'Tanggal tidak valid.';
    b.setDate(b.getDate() + 1);
    $('lInfo').textContent = 'Memuat…';
    const semua = [];
    for (let i = 0; ; ) { // diambil bertahap karena Supabase membatasi baris per permintaan
      const r = await db.from('pesanan').select('*').eq('lunas', true).gte('dibuat', a.toISOString()).lt('dibuat', b.toISOString()).order('id').range(i, i + 999);
      if (no !== urut) return;
      if (r.error) return $('lInfo').textContent = 'Gagal memuat: ' + r.error.message;
      if (!r.data.length) break;
      semua.push(...r.data); i += r.data.length;
    }
    data = semua; $('lUnduh').disabled = !data.length;
    $('lInfo').textContent = 'Hanya pesanan yang sudah lunas.';

    const jumlah = x => x.reduce((t, o) => t + o.total, 0), omzet = jumlah(data);
    const menu = {}, hari = {};
    for (const o of data) {
      const k = ymd(new Date(o.dibuat));
      (hari[k] ||= []).push(o);
      for (const i of o.items) {
        const m = menu[i.nama] ||= { qty: 0, rp: 0 };
        m.qty += i.qty; m.rp += i.qty * i.harga;
      }
    }
    const kotak = (l, v) => `<div class="card"><span class="mute">${l}</span><h2>${v}</h2></div>`;
    const maks = Math.max(1, ...Object.values(hari).map(jumlah));
    $('lIsi').innerHTML = `<div style="display:grid;gap:12px;grid-template-columns:repeat(auto-fit,minmax(150px,1fr))">${kotak('Total omzet', rp(omzet))}${kotak('Jumlah pesanan', data.length)}${kotak('Tunai', rp(jumlah(data.filter(o => cara(o) === 'Tunai'))))}${kotak('QRIS', rp(jumlah(data.filter(o => cara(o) === 'QRIS'))))}</div>` +
      tabel('Penjualan per hari', ['Tanggal', 'Pesanan', 'Omzet', ''], Object.keys(hari).sort().map(k => [tgl(new Date(k + 'T00:00')), hari[k].length, rp(jumlah(hari[k])),
        `<div style="height:10px;border-radius:5px;background:var(--teal);width:${Math.round(jumlah(hari[k]) / maks * 160)}px"></div>`])) +
      tabel('Menu paling laris', ['Menu', 'Terjual', 'Nilai'], Object.entries(menu).sort((x, y) => y[1].qty - x[1].qty).map(([n, m]) => [esc(n), m.qty, rp(m.rp)]));
  }

  function rentang(r) {
    const a = new Date(), b = new Date();
    if (r === 'minggu') a.setDate(a.getDate() - (a.getDay() + 6) % 7); // mulai Senin
    if (r === 'bulan') a.setDate(1);
    $('lDari').value = ymd(a); $('lSampai').value = ymd(b);
    muat();
  }

  function unduh() {
    // tanda petik di depan mencegah isian pelanggan dibaca Excel sebagai rumus
    const sel = v => { let s = String(v ?? ''); if (/^[=+\-@\t\r]/.test(s)) s = "'" + s; return `"${s.replace(/"/g, '""')}"`; };
    const baris = [['No', 'Tanggal', 'Jam', 'Meja', 'Nama', 'Pesanan', 'Cara bayar', 'Total'],
      ...data.map(o => { const d = new Date(o.dibuat); return [o.id, ymd(d), d.toTimeString().slice(0, 5), o.meja, o.nama, o.items.map(i => `${i.qty}x ${i.nama}`).join(', '), cara(o), o.total]; })];
    const u = URL.createObjectURL(new Blob(['\ufeff' + baris.map(b => b.map(sel).join(';')).join('\r\n')], { type: 'text/csv;charset=utf-8' }));
    Object.assign(document.createElement('a'), { href: u, download: `penjualan_${$('lDari').value}_${$('lSampai').value}.csv` }).click();
    setTimeout(() => URL.revokeObjectURL(u), 1000);
  }

  el.querySelectorAll('[data-r]').forEach(b => b.onclick = () => rentang(b.dataset.r));
  $('lTampil').onclick = muat;
  $('lUnduh').onclick = unduh;
  window.bukaLaporan = () => rentang('hari');
})();
