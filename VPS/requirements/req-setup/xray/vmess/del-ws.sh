#!/bin/bash

# MYIP tidak dipakai di script ini; dulu tetap memanggil jaringan
# (wget -qO- ...) yang menambah latensi/timeout. Ambil dari cache lokal saja.
MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
echo "Checking VPS"
clear
NUMBER_OF_CLIENTS=$(grep -c -E "^### " "/etc/xray/config.json")
if [[ ${NUMBER_OF_CLIENTS} == '0' ]]; then
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[44;1;39m     ⇱ Delete Vmess Account ⇲      \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "  • You Dont have any existing clients!"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m" 
echo ""
read -n 1 -s -r -p "   Press any key to back on menu"
m-vmess
exit 1
fi
clear
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[44;1;39m     ⇱ Delete Vmess Account ⇲      \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
grep -E "^### " "/etc/xray/config.json" | cut -d ' ' -f 2-3 | column -t | sort | uniq | nl
echo -e ""
echo -e "  • [NOTE] Press any key to back on menu"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
read -rp "   Input Username : " user
if [ -z "$user" ]; then
m-vmess
exit 1
else
exp=$(grep -wE "^### $user" "/etc/xray/config.json" | cut -d ' ' -f 3 | sort -u | head -n1)
# Hapus SETIAP blok user (ws & grpc bisa punya tanggal berbeda).
# Dulu `$exp` bisa multiline -> sed error "unterminated address regex".
if [ -z "$exp" ]; then
  echo -e "\033[0;31mUser $user tidak ditemukan.\033[0m"
  read -n 1 -s -r -p "   Press any key to back on menu"
  m-vmess
  exit 1
fi
# Helper lock mungkin belum terpasang (instalasi lama, atau
# ins-xray.sh versi lama). Tanpa fallback ini `xray_lock` menjadi
# command-not-found dan `|| exit 1` mematikan menu add/del akun.
if [ -r /usr/local/lib/vps-update/xray-lock.sh ]; then
    . /usr/local/lib/vps-update/xray-lock.sh
fi
command -v xray_lock         >/dev/null 2>&1 || xray_lock()         { return 0; }
command -v xray_unlock       >/dev/null 2>&1 || xray_unlock()       { return 0; }
command -v xray_config_backup >/dev/null 2>&1 || xray_config_backup() { return 0; }
command -v xray_config_restart >/dev/null 2>&1 || xray_config_restart() { systemctl restart xray >/dev/null 2>&1; return 0; }

xray_lock 30 || exit 1
xray_config_backup || true

while IFS= read -r _exp; do
  [ -z "$_exp" ] && continue
  sed -i "/^### $user $_exp/,/^},{/d" /etc/xray/config.json
done < <(grep -wE "^### $user" "/etc/xray/config.json" | cut -d ' ' -f 3 | sort -u)
# Lock dilepas eksplisit SEBELUM validasi/restart: xray -test membaca config
# dan restart bisa memakan waktu; menahan lock selama itu memblokir cron.
xray_unlock 2>/dev/null || true
# Backup + validasi: dulu config langsung di-restart tanpa salinan, sehingga
# pola sed yang salah menghancurkan config tanpa jalan pulih.
if ! xray_config_restart; then
  read -n 1 -s -r -p "   Press any key to back on menu"
  m-vmess
  exit 1
fi
clear
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[44;1;39m     ⇱ Delete Vmess Account ⇲      \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "   • Accound Delete Successfully"
echo -e ""
echo -e "   • Client Name : $user"
echo -e "   • Expired On  : $exp"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m" 
echo ""
read -n 1 -s -r -p "   Press any key to back on menu"
m-vmess
exit 0
fi
