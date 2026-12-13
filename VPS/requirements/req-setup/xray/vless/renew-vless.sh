#!/usr/bin/env bash
set -euo pipefail

CONFIG="/etc/xray/config.json"
SERVICE_NAME="xray"

clear
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "          ⇱ Renew Vless ⇲"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo

NUMBER_OF_CLIENTS=$(grep -c -E "^#& " "$CONFIG" || true)
if [[ "$NUMBER_OF_CLIENTS" -eq 0 ]]; then
    echo "You have no existing clients!"
    echo
    read -n1 -s -r -p "Press any key to back on menu"
    m-vless
    exit 0
fi

# tampilkan daftar user + expire
# `column` tidak selalu terpasang (image minimal). Dengan `set -o pipefail`
# pipeline ini dulu mengembalikan 127 sehingga SELURUH script renew mati
# diam-diam sebelum user sempat memilih akun.
if command -v column >/dev/null 2>&1; then
    grep -E "^#& " "$CONFIG" | awk '{print $2, $3}' | sort -u | column -t
else
    grep -E "^#& " "$CONFIG" | awk '{print $2, $3}' | sort -u | awk '{printf "%-24s %s\n", $1, $2}'
fi
echo
echo -e "\033[31mTap Enter to go back\033[0m"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

# `|| user=""`: pada Ctrl+D `read` mengembalikan non-zero dan `set -e`
# mematikan script tanpa pesan apa pun.
read -rp "Input Username : " user || user=""
if [[ -z "$user" ]]; then
    m-vless
    exit 0
fi

# cari semua baris user
cek_user_lines=$(awk -v u="$user" '$1=="#&" && $2==u {print $0}' "$CONFIG")
if [[ -z "$cek_user_lines" ]]; then
    echo "User not found!"
    read -n1 -s -r -p "Press any key to back on menu"
    m-vless
    exit 1
fi

# ambil tanggal expired pertama (anggap semua sama)
current_exp=$(echo "$cek_user_lines" | head -n1 | awk '{print $3}')
if ! date -d "$current_exp" >/dev/null 2>&1; then
    echo "Tanggal kadaluarsa tidak valid: $current_exp"
    exit 1
fi

read -rp "Expired (days): " masaaktif || masaaktif=""
if ! [[ "$masaaktif" =~ ^[0-9]+$ ]] || [[ "$masaaktif" -le 0 ]]; then
    echo "Masukkan angka hari yang valid (>0)."
    exit 1
fi

today=$(date +%Y-%m-%d)
if [[ $(date -d "$current_exp" +%s) -gt $(date -d "$today" +%s) ]]; then
    new_exp=$(date -d "$current_exp + $masaaktif days" +%Y-%m-%d)
else
    new_exp=$(date -d "$today + $masaaktif days" +%Y-%m-%d)
fi

# Kunci config: cron auto-lock bisa menulis bersamaan. Fallback no-op bila
# helper belum terpasang (instalasi lama) supaya script tidak mati.
if [ -r /usr/local/lib/vps-update/xray-lock.sh ]; then
    . /usr/local/lib/vps-update/xray-lock.sh
fi
command -v xray_lock   >/dev/null 2>&1 || xray_lock()   { return 0; }
command -v xray_unlock >/dev/null 2>&1 || xray_unlock() { return 0; }
xray_lock 30 || exit 1

# backup config
BACKUP_LAST="${CONFIG}.bak.$(date +%Y%m%d%H%M%S)"
cp -a "$CONFIG" "$BACKUP_LAST"

# ganti semua baris user
tmpfile=$(mktemp)
awk -v u="$user" -v ne="$new_exp" '
  {
    if ($1=="#&" && $2==u) {
      print "#& " u " " ne
    } else {
      print $0
    }
  }
' "$CONFIG" > "$tmpfile"

# Tulis ke file asli (bukan `mv`) supaya inode & permission config.json
# tidak berubah mengikuti file sementara dari mktemp.
cat "$tmpfile" > "$CONFIG"
rm -f "$tmpfile"

# Lepas lock SEBELUM validasi/restart: xray -test membaca config dan restart
# butuh waktu; menahan lock selama itu memblokir cron auto-lock.
xray_unlock 2>/dev/null || true

# Validasi SEBELUM restart. Dulu xray langsung di-restart: bila hasil edit
# merusak JSON, xray gagal start dan SEMUA akun down tanpa pesan jelas.
if command -v xray >/dev/null 2>&1 && ! xray -test -config "$CONFIG" >/dev/null 2>&1; then
    echo "❌ config.json tidak valid — perubahan dibatalkan."
    [ -n "${BACKUP_LAST:-}" ] && [ -f "$BACKUP_LAST" ] && cp -f "$BACKUP_LAST" "$CONFIG"
    read -n1 -s -r -p "Press any key to back to menu"
    m-vless
    exit 1
fi

systemctl restart "$SERVICE_NAME" >/dev/null 2>&1 || true

clear
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo " VLESS Account Was Successfully Renewed"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo
echo " Client Name : $user"
echo " Expired On  : $new_exp"
echo
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo
read -n1 -s -r -p "Press any key to back on menu"
m-vless
