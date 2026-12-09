---
name: cek-macbook-bekas
description: Cek menyeluruh MacBook/Mac bekas (second) sebelum dibeli lalu beri skor kondisi /10 dan rekomendasi beli/nego/jangan. Pakai saat user mau beli MacBook second, minta "cek macbook bekas", "apa yang perlu dicek di macbook", "nilai kondisi macbook ini", atau menempelkan output check-macbook.sh.
---

# Cek MacBook Bekas

Skill ini netral provider (Claude Code, opencode, Codex, dll). Semua cek otomatis ada di
`check-macbook.sh` di folder yang sama dengan file ini. Script bash murni, tanpa sudo,
tanpa internet, tidak mengubah apa pun di Mac.

## Alur

1. **Sebelum ketemu penjual** — sampaikan ke user:
   - Minta nomor seri, cek di https://checkcoverage.apple.com (model asli, tanggal beli, garansi/AppleCare).
   - Cocokkan model + tahun di https://everymac.com, bandingkan harga pasaran.
   - Tanya: pernah servis/ganti part? Ada nota/dus? Laptop pribadi atau kantor (risiko MDM)?
   - Bawa: flashdisk/aksesori USB-C, earphone, charger sendiri bila ada, script ini.
2. **Di tempat penjual** — jalankan script di Mac yang mau dibeli:
   - Bila agent berjalan DI Mac tersebut: jalankan `bash <folder skill>/check-macbook.sh --auto`,
     lalu tanyakan cek fisik (daftar pertanyaan di bagian akhir script) satu per satu ke user.
   - Bila agent TIDAK di Mac tersebut: beri user isi `check-macbook.sh` untuk disalin (AirDrop,
     flashdisk, atau buka Terminal lalu `cat > check.sh`, tempel, Ctrl+D), lalu minta user
     menjalankan `bash check.sh` dan menjawab pertanyaan y/n. Minta user menempelkan hasilnya.
3. **Nilai hasil** — tampilkan skor `X/10` dari script, jelaskan tiap minus, dan beri saran
   nego (mis. ganti baterai resmi ±Rp2-3 juta, layar jauh lebih mahal). Jika ada BLOCKER,
   tegaskan jangan bayar sampai beres.

## Cara skor (dimulai dari 10, dikurangi)

| Temuan | Potongan |
|---|---|
| Baterai <70% / <80% / <85% / <90% | 3 / 2 / 1 / 0.5 |
| Kondisi baterai bukan Normal | 1 |
| Cycle >1000 / >700 | 1 / 0.5 |
| SMART SSD gagal | 3 |
| Wear SSD >50% / >20% (butuh smartctl) | 1.5 / 0.5 |
| Kernel panic 60 hari ≥3 / ≥1 | 2 / 1 |
| Kamera/Wi-Fi/Bluetooth tidak terdeteksi | 1 masing-masing |
| Cek fisik: seri beda, layar cacat, baterai kembung, Diagnostics error | 2 masing-masing |
| Cek fisik: True Tone hilang, engsel, bodi, keyboard, trackpad, port, panas | 1 masing-masing |
| Cek fisik: Touch ID, speaker/mic, kamera/koneksi, bekas bongkar/air | 0.5 masing-masing |

**BLOCKER** (skor maksimal 3, jangan bayar): Activation Lock aktif, Find My aktif,
terdaftar MDM/DEP, atau belum bisa di-reset bersih / muncul layar Remote Management.

Verdict: ≥8.5 layak beli, 7-8.4 beli dengan nego, 5-6.9 nego keras atau cari unit lain, <5 jangan beli.

Mode `--auto` belum menilai cek fisik, jadi skornya optimis. Selalu lengkapi cek fisik.
