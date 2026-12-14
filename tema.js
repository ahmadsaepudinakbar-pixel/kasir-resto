// Nama resto, logo, dan tema warna untuk semua halaman (disimpan di tabel pengaturan)
(() => {
  const REST = 'https://lepuanmhwmltgiyrhghc.supabase.co/rest/v1/pengaturan?select=kunci,nilai&kunci=in.(nama,logo,latar,tema,alamat,hp)';
  const KEY = 'sb_publishable_2NYOMYl2xNeb4kwcp7d24g_tmAX5qs9';
  const WARNA = { // [utama, gelap, aksen]
    merah: ['#b91c1c', '#7f1d1d', '#f5b800'], hijau: ['#15803d', '#14532d', '#84cc16'],
    biru: ['#1d4ed8', '#172554', '#38bdf8'], ungu: ['#7e22ce', '#3b0764', '#f0abfc'],
    hitam: ['#27272a', '#09090b', '#d4a94a']
  };
  const AWAL = 'Resto Kalensari';
  const judulAsli = document.title;
  let lama = AWAL;
  function pakai(t) {
    window.TEMA = t;
    let s = document.getElementById('gayaTema');
    if (!s) { s = document.createElement('style'); s.id = 'gayaTema'; document.head.append(s); }
    let css = '';
    if (WARNA[t.tema]) {
      const [m, g, k] = WARNA[t.tema];
      css += `:root{--m:${m};--k:${k};--g1:${g};--g2:${m};--lime:${k};--teal:${k}}
        nav a.on,.pill.ok{background:${m}!important}`;
    }
    const logo = /^https:\/\//.test(t.logo || '') ? t.logo : '';
    if (logo) css += `.i-logo,.i-logoresto,body.resto #judul::before{background:url(${JSON.stringify(logo)}) center/contain no-repeat!important}`;
    const latar = /^https:\/\//.test(t.latar || '') ? t.latar : '';
    if (latar) css += `body.stafbg,body.resto{background-image:url(${JSON.stringify(latar)})!important}`;
    s.textContent = css;

    const nama = t.nama || AWAL;
    document.title = judulAsli.replace(AWAL, nama).replace('Kalensari', t.nama ? nama : 'Kalensari');
    const h = document.getElementById('judul');
    if (h?.firstChild?.nodeType === 3 && h.firstChild.textContent.includes(lama))
      h.firstChild.textContent = h.firstChild.textContent.replace(lama, nama);
    document.querySelectorAll('.i-logo,.i-logoresto').forEach(e => e.setAttribute('aria-label', nama));
    lama = nama;
    if (logo && typeof ICONS !== 'undefined') {
      ICONS.logo = logo;
      const e = document.querySelector('[data-i="logo"]');
      if (e) { const g = new Image(); g.src = logo; g.alt = nama; e.classList.add('has'); e.replaceChildren(g); }
    }
  }
  window.pakaiTema = t => { try { localStorage.setItem('tema', JSON.stringify(t)); } catch (e) {} pakai(t); };
  try { pakai(JSON.parse(localStorage.getItem('tema')) || {}); } catch (e) { pakai({}); }
  // .i-logoresto baru dibuat setelah halaman masuk staf digambar, CSS di atas tetap berlaku
  fetch(REST, { headers: { apikey: KEY } })
    .then(r => r.ok ? r.json() : null)
    .then(r => r && window.pakaiTema(Object.fromEntries(r.map(x => [x.kunci, x.nilai]))))
    .catch(() => {});
})();
