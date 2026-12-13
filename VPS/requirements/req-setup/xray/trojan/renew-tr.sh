#!/bin/bash

# MYIP tidak dipakai di script ini; dulu tetap memanggil jaringan
# (wget -qO- ...) yang menambah latensi/timeout. Ambil dari cache lokal saja.
MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
echo "Checking VPS"
clear

NUMBER_OF_CLIENTS=$(grep -c -E "^#! " "/etc/xray/config.json")
if [[ ${NUMBER_OF_CLIENTS} == '0' ]]; then
    clear
    echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
    echo -e "\E[44;1;39m          ⇱ Renew Trojan ⇲         \E[0m"
    echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
    echo ""
    echo "You have no existing clients!"
    echo ""
    echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
    echo ""
    read -n 1 -s -r -p "Press any key to return to menu"
    m-trojan
    exit 0
fi

clear
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[44;1;39m          ⇱ Renew Trojan ⇲         \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo ""
grep -E "^#! " "/etc/xray/config.json" | cut -d ' ' -f 2-3 | column -t | sort | uniq
echo ""
echo -e "\033[31mTap Enter to go back\033[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
read -rp "Input Username : " user

if [ -z "$user" ]; then
    m-trojan
    exit 0
fi

cek_user=$(grep -wE "^#! $user" /etc/xray/config.json)
if [[ -z "$cek_user" ]]; then
    echo "User not found!"
    read -n 1 -s -r -p "Press any key to return to menu"
    m-trojan
    exit 0
fi

read -p "Expired (days): " masaaktif
# Ambil tanggal PERTAMA saja. Dulu `sort | uniq` bisa menghasilkan dua baris
# (blok ws & grpc beda tanggal) -> `date -d "$exp"` gagal dan hitungan kacau.
exp=$(echo "$cek_user" | head -n1 | cut -d ' ' -f 3)
if ! date -d "$exp" >/dev/null 2>&1; then
    echo "Tanggal kadaluarsa tidak valid: $exp"
    read -n 1 -s -r -p "Press any key to return to menu"
    m-trojan
    exit 1
fi
if ! [[ "$masaaktif" =~ ^[0-9]+$ ]] || [[ "$masaaktif" -le 0 ]]; then
    echo "Masukkan angka hari yang valid (>0)."
    read -n 1 -s -r -p "Press any key to return to menu"
    m-trojan
    exit 1
fi
now=$(date +%Y-%m-%d)
d1=$(date -d "$exp" +%s)
d2=$(date -d "$now" +%s)
exp2=$(( (d1 - d2) / 86400 ))
exp3=$((exp2 + masaaktif))
exp4=$(date -d "$exp3 days" +"%Y-%m-%d")

# Kunci config: cron auto-lock bisa menulis bersamaan. Fallback no-op bila
# helper belum terpasang (instalasi lama) supaya script tidak mati.
if [ -r /usr/local/lib/vps-update/xray-lock.sh ]; then
    . /usr/local/lib/vps-update/xray-lock.sh
fi
command -v xray_lock   >/dev/null 2>&1 || xray_lock()   { return 0; }
command -v xray_unlock >/dev/null 2>&1 || xray_unlock() { return 0; }
xray_lock 30 || exit 1

# Backup lalu ganti SEMUA baris user (ws & grpc), bukan hanya yang cocok pertama.
BACKUP_LAST="/etc/xray/config.json.bak.$(date +%Y%m%d%H%M%S)"
cp -a /etc/xray/config.json "$BACKUP_LAST"
_tmp=$(mktemp)
awk -v u="$user" -v ne="$exp4" '
  { if ($1=="#!" && $2==u) print "#! " u " " ne; else print $0 }
' /etc/xray/config.json > "$_tmp"

# Tulis ke file asli (bukan `mv`) supaya inode, mode, dan owner config.json
# tidak berubah mengikuti file sementara dari mktemp. Xray berjalan sebagai
# www-data dan butuh mode/owner asli agar tetap bisa membaca config.
if [ -s "$_tmp" ]; then
    cat "$_tmp" > /etc/xray/config.json
fi
rm -f "$_tmp"

# Lepas lock SEBELUM validasi/restart: xray -test membaca config dan restart
# butuh waktu; menahan lock selama itu memblokir cron auto-lock.
xray_unlock 2>/dev/null || true

# Validasi SEBELUM restart: hasil awk yang rusak tidak boleh mematikan xray.
if command -v xray >/dev/null 2>&1 && ! xray -test -config /etc/xray/config.json >/dev/null 2>&1; then
    echo "❌ config.json tidak valid — perubahan dibatalkan."
    [ -f "$BACKUP_LAST" ] && cp -f "$BACKUP_LAST" /etc/xray/config.json
    read -n 1 -s -r -p "Press any key to return to menu"
    m-trojan
    exit 1
fi

systemctl restart xray > /dev/null 2>&1

clear
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo " Trojan Account Was Successfully Renewed"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo ""
echo " Client Name : $user"
echo " Expired On  : $exp4"
echo ""
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo ""
read -n 1 -s -r -p "Press any key to return to menu"
m-trojan
