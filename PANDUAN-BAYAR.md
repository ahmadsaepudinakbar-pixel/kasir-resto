# Pasang pembayaran otomatis (uji di sandbox dulu)

1. **Supabase**: jalankan `langganan-bayar.sql` di SQL Editor.
2. **DomaiNesia** > DNS Management: tambah record A, nama `bayar`, isi `139.190.101.234`.
3. **Laptop** (PowerShell, di folder berisi file ini; ganti IP/kunci bila perlu):

       ssh -i $HOME\.ssh\kalensari kalensari@139.190.101.234 "mkdir -p ninaresto-bayar"
       scp -i $HOME\.ssh\kalensari bayar.js bayar.env.contoh ninaresto-bayar.service nginx-bayar.conf kalensari@139.190.101.234:ninaresto-bayar/

4. **VPS** (setelah `ssh`):

       node -v                      # harus 18 atau lebih baru
       ss -ltn | grep 8787          # harus kosong (port belum dipakai)
       cd ~/ninaresto-bayar
       cp bayar.env.contoh bayar.env && chmod 600 bayar.env && nano bayar.env
       sudo cp ninaresto-bayar.service /etc/systemd/system/
       sudo systemctl daemon-reload && sudo systemctl enable --now ninaresto-bayar
       sudo cp nginx-bayar.conf /etc/nginx/conf.d/ninaresto-bayar.conf
       sudo nginx -t && sudo systemctl reload nginx
       sudo certbot --nginx -d bayar.kalensari.web.id

5. **GitHub**: unggah `admin-resto.html` yang baru.
6. **Uji sandbox**: resto percobaan > Pengaturan > Akun & Paket > Bayar dengan QRIS, lalu
   simulasikan pembayaran di dashboard sandbox. Masa aktif harus bertambah satu kali saja.
7. **Produksi**: daftarkan `https://bayar.kalensari.web.id` di my.ipaymu.com/domain
   (verifikasi paling lama 2 hari kerja). Ganti IPAYMU_BASE, VA, dan KEY di bayar.env, lalu
   `sudo systemctl restart ninaresto-bayar`. Uji sekali dengan pembayaran sungguhan.

Melihat galat: `journalctl -u ninaresto-bayar -n 50`
