@echo off
REM Jalankan di folder ini. Perlu Node.js (https://nodejs.org) terpasang.
REM Pertama kali, Bubblewrap akan menawarkan mengunduh JDK dan Android SDK: jawab Y.
call npm i -g @bubblewrap/cli
REM Buat proyek dari manifest yang SUDAH online (upload dulu semua file ke server):
call bubblewrap init --manifest=https://resto.kalensari.web.id/manifest.webmanifest
REM Hasil: app-release-bundle.aab (unggah ke Play Console) dan app-release-signed.apk (uji coba)
call bubblewrap build
echo.
echo Lihat sidik jari SHA-256 kunci Anda:
call bubblewrap fingerprint list
pause
