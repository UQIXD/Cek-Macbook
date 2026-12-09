#!/bin/bash
# Cek kondisi MacBook bekas sebelum dibeli. Jalankan di Terminal Mac yang mau dibeli:
#   bash check-macbook.sh          # cek otomatis + pertanyaan cek fisik (y/n)
#   bash check-macbook.sh --auto   # cek otomatis saja (skor belum termasuk cek fisik)
# Tidak butuh sudo, tidak butuh internet, tidak mengubah apa pun di Mac.

if ! command -v system_profiler >/dev/null 2>&1; then
  echo "Script ini harus dijalankan di macOS (Terminal di MacBook yang mau dibeli)." >&2
  exit 1
fi

export LC_ALL=C
AUTO=0
[ "$1" = "--auto" ] && AUTO=1
[ -t 0 ] || AUTO=1

score=10
blocked=0
notes=""
deduct() { score=$(awk -v s="$score" -v d="$1" 'BEGIN{print s-d}'); notes="$notes
  - $2 (-$1)"; }
block() { blocked=1; notes="$notes
  - BLOCKER: $1"; }
info() { notes="$notes
  - Info: $1"; }
# field "<output system_profiler>" "<nama kolom>" -> nilai kolom pertama yang cocok persis
field() { awk -F': ' -v k="$2" '{n=$1; sub(/^ +/,"",n); if (n==k) {v=$2; sub(/^ +/,"",v); print v; exit}}' <<<"$1"; }

hw=$(system_profiler SPHardwareDataType 2>/dev/null)
pw=$(system_profiler SPPowerDataType 2>/dev/null)
disk=$(diskutil info disk0 2>/dev/null)

echo "== Spesifikasi =="
for k in "Model Name" "Model Identifier" "Chip" "Processor Name" "Memory" "Serial Number (system)"; do
  v=$(field "$hw" "$k")
  [ -n "$v" ] && printf '  %-24s %s\n' "$k" "$v"
done
printf '  %-24s %s\n' "Storage" "$(field "$disk" "Disk Size" | cut -d'(' -f1)"
printf '  %-24s %s\n' "macOS" "$(sw_vers -productVersion 2>/dev/null)"

echo "== Kunci & kepemilikan =="
al=$(field "$hw" "Activation Lock Status")
printf '  %-24s %s\n' "Activation Lock" "${al:-tidak terbaca}"
[ "$al" = "Enabled" ] && block "Activation Lock aktif. Penjual wajib logout Apple ID & matikan Find My"
if nvram fmm-mobileme-token-FMM >/dev/null 2>&1; then
  printf '  %-24s %s\n' "Find My Mac" "AKTIF"
  block "Find My Mac masih aktif"
else
  printf '  %-24s %s\n' "Find My Mac" "mati"
fi
mdm=$(profiles status -type enrollment 2>/dev/null)
echo "$mdm" | sed 's/^/  /'
if echo "$mdm" | grep -q "Yes"; then
  block "Terdaftar MDM/DEP (laptop kantor/sekolah), bisa dikunci jarak jauh oleh pemilik aslinya"
fi
if defaults read MobileMeAccounts Accounts 2>/dev/null | grep -q AccountID; then
  info "Apple ID penjual masih login. Minta logout + Erase All Content and Settings di depanmu"
fi

echo "== Baterai =="
cycles=$(field "$pw" "Cycle Count")
if [ -n "$cycles" ]; then
  cond=$(field "$pw" "Condition")
  cap=$(field "$pw" "Maximum Capacity" | tr -dc 0-9)
  if [ -z "$cap" ]; then
    bi=$(ioreg -r -c AppleSmartBattery 2>/dev/null)
    max=$(awk -F' = ' '/"MaxCapacity" = /{print $2; exit}' <<<"$bi")
    raw=$(awk -F' = ' '/"AppleRawMaxCapacity" = /{print $2; exit}' <<<"$bi")
    des=$(awk -F' = ' '/"DesignCapacity" = /{print $2; exit}' <<<"$bi")
    # Apple Silicon: MaxCapacity berupa persen, mAh aslinya di AppleRawMaxCapacity
    [ -n "$raw" ] && max=$raw
    [ -n "$max" ] && [ -n "$des" ] && [ "$des" -gt 0 ] && cap=$((max * 100 / des))
  fi
  printf '  %-24s %s\n' "Cycle count" "$cycles" "Kondisi" "${cond:-?}" "Kapasitas maksimum" "${cap:-?}%"
  printf '  %-24s %s\n' "Charger" "$(field "$pw" "Wattage (W)")W terhubung: $(field "$pw" "Connected")"
  if [ -n "$cap" ]; then
    if [ "$cap" -lt 70 ]; then deduct 3 "Kesehatan baterai $cap% (<70%, harus ganti)"
    elif [ "$cap" -lt 80 ]; then deduct 2 "Kesehatan baterai $cap% (<80%)"
    elif [ "$cap" -lt 85 ]; then deduct 1 "Kesehatan baterai $cap%"
    elif [ "$cap" -lt 90 ]; then deduct 0.5 "Kesehatan baterai $cap%"
    fi
  fi
  [ -n "$cond" ] && [ "$cond" != "Normal" ] && deduct 1 "Kondisi baterai: $cond"
  if [ "$cycles" -gt 1000 ]; then deduct 1 "Cycle count $cycles (>1000, batas desain Apple)"
  elif [ "$cycles" -gt 700 ]; then deduct 0.5 "Cycle count $cycles (>700)"
  fi
  laptop=1
else
  echo "  Tidak ada baterai terdeteksi"
  laptop=0
fi

echo "== Penyimpanan =="
smart=$(field "$disk" "SMART Status")
printf '  %-24s %s\n' "SMART status" "${smart:-tidak terbaca}"
case "$smart" in
  Verified|"") ;;
  *) deduct 3 "SMART SSD: $smart" ;;
esac
if command -v smartctl >/dev/null 2>&1; then
  sm=$(smartctl -a disk0 2>/dev/null)
  used=$(awk -F: '/Percentage Used/{gsub(/[^0-9]/,"",$2); print $2; exit}' <<<"$sm")
  printf '  %-24s %s\n' "SSD terpakai (wear)" "${used:-?}%" "Data ditulis" "$(awk -F: '/Data Units Written/{sub(/^ +/,"",$2); print $2; exit}' <<<"$sm")"
  if [ -n "$used" ]; then
    if [ "$used" -gt 50 ]; then deduct 1.5 "Wear SSD $used%"
    elif [ "$used" -gt 20 ]; then deduct 0.5 "Wear SSD $used%"
    fi
  fi
else
  info "smartctl tidak ada, wear SSD tidak dicek (opsional: brew install smartmontools)"
fi

echo "== Kesehatan sistem =="
panics=$(find /Library/Logs/DiagnosticReports ~/Library/Logs/DiagnosticReports -name '*panic*' -mtime -60 2>/dev/null | wc -l | tr -d ' ')
printf '  %-24s %s\n' "Kernel panic 60 hari" "$panics"
if [ "$panics" -ge 3 ]; then deduct 2 "$panics kernel panic dalam 60 hari (sering crash/restart sendiri)"
elif [ "$panics" -ge 1 ]; then deduct 1 "$panics kernel panic dalam 60 hari"
fi
if [ "$laptop" = 1 ]; then
  system_profiler SPCameraDataType 2>/dev/null | grep -q "Model ID" || deduct 1 "Kamera tidak terdeteksi"
fi
networksetup -listallhardwareports 2>/dev/null | grep -q "Wi-Fi" || deduct 1 "Wi-Fi tidak terdeteksi"
system_profiler SPBluetoothDataType 2>/dev/null | grep -q "Address" || deduct 1 "Bluetooth tidak terdeteksi"
system_profiler SPDisplaysDataType 2>/dev/null | awk -F': ' '/Resolution/{sub(/^ +/,"",$2); print "  Layar                    " $2}'

# ask <bobot|B> "<pertanyaan>" "<catatan bila jawaban n>"
ask() {
  while :; do
    read -r -p "  $2 [y/n/s=skip] " a || a=s
    case "$a" in
      y|Y) return ;;
      n|N) if [ "$1" = B ]; then block "$3"; else deduct "$1" "$3"; fi; return ;;
      s|S) info "Dilewati: $2"; return ;;
    esac
  done
}

if [ "$AUTO" = 0 ]; then
  echo "== Cek fisik (jawab y=aman, n=bermasalah, s=lewati) =="
  ask 2 "Nomor seri di bodi bawah (dan dus, bila ada) SAMA dengan nomor seri di atas?" "Nomor seri bodi/dus beda (bodi/logic board ganti atau barang bermasalah)"
  # Tes layar: halaman warna penuh, klik/spasi ganti warna, Esc keluar
  t="${TMPDIR:-/tmp}/tes-layar.html"
  cat > "$t" <<'HTML'
<!doctype html><title>Tes layar</title><style>html,body{margin:0;height:100%;cursor:none}p{font:20px sans-serif;color:#888;text-align:center;padding-top:40vh}</style>
<body><p>Klik untuk layar penuh &amp; ganti warna. Spasi/klik = warna berikutnya, Esc = keluar.</p><script>
var c=["#fff","#000","#f00","#0f0","#00f","#808080"],i=-1;
function next(){if(!document.fullscreenElement)document.documentElement.requestFullscreen&&document.documentElement.requestFullscreen();
i=(i+1)%c.length;document.body.innerHTML="";document.body.style.background=c[i];}
onclick=next;onkeydown=function(e){if(e.key==" ")next();};
</script>
HTML
  open "$t" 2>/dev/null && echo "  Tes layar dibuka di browser: cek tiap warna, cari titik mati/garis/noda/bayangan."
  ask 2 "Layar bebas dead pixel, garis, noda/coating mengelupas, bayangan, backlight bocor? (tes warna penuh putih/hitam/merah/hijau/biru)" "Ada cacat layar"
  ask 1 "True Tone masih ada di System Settings > Displays? (model 2018 ke atas; y bila model lama tanpa True Tone)" "True Tone hilang (layar kemungkinan pernah diganti non-ori)"
  ask 1 "Engsel kokoh, layar tidak turun sendiri, tidak berkedip/gelap saat dibuka-tutup pelan?" "Masalah engsel/kabel layar (flexgate)"
  ask 2 "Bodi bawah rata, trackpad tidak terangkat, laptop tidak goyang di meja? (tanda baterai kembung)" "Indikasi baterai kembung, berbahaya"
  ask 1 "Bodi bebas penyok/retak/bengkok? (baret halus = y)" "Bodi penyok/retak"
  ask 1 "Semua tombol keyboard berfungsi, tidak macet/dobel, backlight keyboard nyala?" "Keyboard bermasalah"
  ask 1 "Trackpad klik rata di semua sisi, Force Touch terasa, gestur multi-jari lancar?" "Trackpad bermasalah"
  ask 0.5 "Touch ID / tombol power berfungsi?" "Touch ID/power bermasalah"
  ask 1 "Semua port bisa mengisi daya & membaca flashdisk/aksesori, MagSafe/jack audio berfungsi?" "Ada port mati"
  ask 0.5 "Speaker jernih di volume maksimal (tidak pecah), mikrofon merekam?" "Speaker/mic bermasalah"
  ask 0.5 "Kamera jernih (Photo Booth), Wi-Fi & Bluetooth tersambung stabil?" "Kamera/Wi-Fi/Bluetooth bermasalah"
  ask 1 "Tidak panas berlebih & kipas tidak bising setelah 10 menit putar video 4K?" "Panas/kipas tidak wajar"
  ask 0.5 "Tidak ada bekas air/korosi, sekrup bawah tidak dol (tanda pernah dibongkar)?" "Bekas bongkar/kena air"
  ask 2 "Apple Diagnostics lulus tanpa kode error? (Apple Silicon: matikan, tahan power sampai Options, lalu Cmd+D. Intel: nyalakan sambil tahan D)" "Apple Diagnostics menemukan error"
  ask B "Penjual sudah logout iCloud & Erase All Content and Settings di depanmu, dan setelah reset TIDAK muncul layar Remote Management?" "Belum di-reset bersih atau muncul Remote Management (MDM)"
fi

final=$(awk -v s="$score" -v b="$blocked" 'BEGIN{if (s<0) s=0; if (b && s>3) s=3; printf "%.1f", s}')
verdict=$(awk -v s="$final" -v b="$blocked" 'BEGIN{
  if (b) print "JANGAN BAYAR dulu sampai blocker beres";
  else if (s>=8.5) print "Sangat bagus, layak beli";
  else if (s>=7) print "Bagus, beli dengan nego sesuai minusnya";
  else if (s>=5) print "Banyak minus, nego keras atau cari unit lain";
  else print "Jangan beli";
}')

echo
echo "================================"
echo "  SKOR: $final/10  ->  $verdict"
echo "================================"
[ -n "$notes" ] && echo "Catatan:$notes"
[ "$AUTO" = 1 ] && echo "PERHATIAN: cek fisik belum dinilai (mode --auto), skor bisa lebih rendah setelah cek fisik."
echo "Cek juga garansi/AppleCare: https://checkcoverage.apple.com (pakai nomor seri di atas)."
