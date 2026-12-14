// Nama resto, logo, dan tema warna untuk semua halaman (disimpan di tabel pengaturan)
(() => {
  const REST = 'https://lepuanmhwmltgiyrhghc.supabase.co/rest/v1/pengaturan?select=kunci,nilai&kunci=in.(nama,logo,latar,tema,alamat,hp)';
  const KEY = 'sb_publishable_2NYOMYl2xNeb4kwcp7d24g_tmAX5qs9';
  const WARNA = { // [utama, gelap, aksen]
    merah: ['#b91c1c', '#7f1d1d', '#f5b800'], hijau: ['#15803d', '#14532d', '#84cc16'],
    biru: ['#1d4ed8', '#172554', '#38bdf8'], ungu: ['#7e22ce', '#3b0764', '#f0abfc'],
    hitam: ['#27272a', '#09090b', '#d4a94a'],
    pedas: ['#c2170a', '#6b0f05', '#ffb000'],
    kopi: ['#7a4a2a', '#3b2012', '#e7c9a0'], bakso: ['#d11f12', '#8a0f08', '#ffd21f'],
    minuman: ['#d6427f', '#7b4bb3', '#8fe3d6'], nasi: ['#3f7d20', '#1f4210', '#e3b566']
  };
  // Template per jenis usaha: motif, background, ikon judul, dan gaya kartu
  const svg = (w, isi) => `url("data:image/svg+xml,${encodeURIComponent(`<svg xmlns='http://www.w3.org/2000/svg' width='${w}' height='${w}'>${isi}</svg>`)}")`;
  const TPL = {
    pedas: { ikon: '🌶️', warna: '#e8590c', sudut: '22px 8px', garis: '3px dashed',
      latar: svg(140, "<g id='c'><path d='M28 30C52 34 60 56 48 80C50 58 40 46 24 42Z' fill='#ff4d1f'/><path d='M24 42Q18 32 28 30Q34 34 24 42M27 31Q24 22 32 18' fill='#3f8f2f' stroke='#3f8f2f' stroke-width='3'/></g><use href='#c' transform='translate(120 60) rotate(40)'/>") + ', linear-gradient(160deg,#c2170a,#e8590c 55%,#6b0f05)',
      lain: 'body.resto .bar button{border-radius:999px}' },
    kopi: { ikon: '☕', warna: '#a9744f', sudut: '10px', garis: '2px solid',
      latar: svg(110, "<g fill='#a9744f' opacity='.45'><ellipse cx='28' cy='30' rx='11' ry='16' transform='rotate(35 28 30)'/><ellipse cx='82' cy='82' rx='11' ry='16' transform='rotate(-40 82 82)'/></g><path d='M20 41Q34 32 36 19M75 71Q80 86 90 92' stroke='#3b2012' stroke-width='3' fill='none'/>") + ', linear-gradient(180deg,#5a3822,#2a170c)',
      lain: 'body.resto .box{background:#fbf3e6}' },
    bakso: { ikon: '🍜', warna: '#ffb300', sudut: '18px', garis: '4px solid',
      latar: svg(120, "<circle cx='30' cy='30' r='14' fill='#ffd21f' opacity='.35'/><circle cx='90' cy='90' r='9' fill='#ffd21f' opacity='.35'/><path d='M60 20q12 10 0 20t0 20M10 80q10 10 20 0t20 0' stroke='#ffe58a' stroke-width='4' fill='none' opacity='.4'/>") + ', linear-gradient(180deg,#d11f12,#8a0f08)',
      lain: 'body.resto .qt button,body.resto .bar button{min-height:56px;font-size:1.2rem}' },
    minuman: { ikon: '🧋', warna: '#f4a6c6', sudut: '24px', garis: '2px solid',
      latar: svg(100, "<circle cx='20' cy='22' r='10' fill='#fff' opacity='.45'/><circle cx='68' cy='62' r='16' fill='#fff' opacity='.3'/><circle cx='30' cy='82' r='5' fill='#fff' opacity='.5'/>") + ', linear-gradient(160deg,#ffc2d9,#d9c2ff 50%,#b8efe6)',
      lain: `body.resto #app{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));column-gap:10px;align-content:start}
        body.resto #app>:not(.item){grid-column:1/-1}
        body.resto .item{flex-direction:column;text-align:center;padding:8px}
        body.resto .item img{width:100%;height:auto;aspect-ratio:1}
        body.resto .item .inf{width:100%}
        body.resto .item .qt{justify-content:center}` },
    nasi: { ikon: '🍚', warna: '#b9863b', sudut: '6px 20px', garis: '3px double',
      latar: 'linear-gradient(rgba(38,74,22,.86),rgba(24,48,13,.94)), ' + svg(48, "<rect width='48' height='48' fill='#c99a52'/><g fill='#e3b566' stroke='#8a632c'><path d='M1 1h22v7H1zM1 9h22v7H1zM1 17h22v6H1zM25 25h22v7H25zM25 33h22v7H25zM25 41h22v6H25z'/><path d='M25 1h7v22h-7zM33 1h7v22h-7zM41 1h6v22h-6zM1 25h7v22H1zM9 25h7v22H9zM17 25h6v22h-6z'/></g>"),
      lain: 'body.resto .box{background:#fffdf2}' }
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
    const p = TPL[t.tema];
    if (p) {
      if (!latar) css += `body.stafbg,body.resto{background:${p.latar} fixed!important}`;
      css += `body.resto .box{border:${p.garis} ${p.warna};border-radius:${p.sudut}}
        body.resto .tabs{border:3px solid var(--k)}
        body.resto .item img{border-radius:${p.sudut};border:3px solid ${p.warna}}
        body.resto h2::before{content:"${p.ikon} "}${p.lain}`;
    }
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
