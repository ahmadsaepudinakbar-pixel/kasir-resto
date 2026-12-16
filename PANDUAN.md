# NINARESTO ke Play Store (PWA + Trusted Web Activity)

## 1. Unggah ke server (resto.kalensari.web.id)
- manifest.webmanifest, sw.js, offline.html  -> akar situs
- folder icons/                              -> akar situs
- tempel isi tempel-di-head.txt ke admin-resto.html (head dan sebelum </body>)
- Ganti ikon icons/*.png dengan logo asli Anda (192x192, 512x512, dan maskable 512x512 dengan area aman di tengah)
- Cek di Chrome: F12 > Application > Manifest, harus tanpa error dan ada "Installable"

## 2. Bangun aplikasi
Jalankan buat-aplikasi.bat. Simpan file android.keystore dan passwordnya baik-baik:
kalau hilang, aplikasi tidak bisa diperbarui.
(Alternatif tanpa instalasi: pwabuilder.com, masukkan https://resto.kalensari.web.id/admin-resto.html, pilih Android.)

## 3. Verifikasi domain (supaya tanpa bilah alamat)
Isi sha256_cert_fingerprints di .well-known/assetlinks.json dengan:
- sidik jari dari `bubblewrap fingerprint list`, DAN
- sidik jari "App signing key" dari Play Console (Setup > App signing) setelah aplikasi diunggah.
Unggah ke https://resto.kalensari.web.id/.well-known/assetlinks.json (harus terbuka langsung, tanpa redirect).

## 4. Play Console
Akun developer (biaya sekali bayar US$25) > Buat aplikasi > unggah app-release-bundle.aab >
isi data aplikasi, kebijakan privasi (wajib, ada URL), screenshot, ikon 512 px, feature graphic 1024x500.
Akun pribadi baru biasanya wajib uji tertutup dengan sekitar 12 penguji selama 14 hari sebelum bisa rilis produksi.
Setiap update: naikkan appVersionCode di twa-manifest.json lalu `bubblewrap update` dan `bubblewrap build`.
