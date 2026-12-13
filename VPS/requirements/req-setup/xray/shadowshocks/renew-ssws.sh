#!/bin/bash
#Benjamin-Dev
#==========================================
#Color
RED='\033[0;31m'
NC='\033[0m'
GREEN='\033[0;32m'
ORANGE='\033[0;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
CYAN='\033[0;36m'
LIGHT='\033[0;37m'
#==========================================
#Tokomard

# IP publik dengan fallback berlapis. Dulu `MYIP=$(wget -qO- ...)`:
# kalau jaringan/DNS gagal, MYIP kosong dan link config tercetak
# sebagai "http://:81/..." (host hilang).
_get_myip() {
    local ip
    for src in https://ipv4.icanhazip.com https://ifconfig.co https://api.ipify.org; do
        ip="$(curl -fsSL --connect-timeout 8 --max-time 15 "$src" 2>/dev/null | tr -d '[:space:]')"
        if printf '%s' "$ip" | grep -qE '^[0-9]{1,3}(\.[0-9]{1,3}){3}$'; then
            printf '%s' "$ip"; return 0
        fi
    done
    ip="$(hostname -I 2>/dev/null | awk '{print $1}')"
    printf '%s' "$ip"
}
MYIP="$(_get_myip)"
echo "Checking VPS"
# Fail-closed: IP harus terdaftar di daftar lisensi (ipmini), bukan
# membandingkan variabel dengan dirinya sendiri (yang selalu true).
_licensed() {
    local f
    for f in /etc/xray/ipmini /etc/xray/ipmini.local; do
        [ -s "$f" ] || continue
        awk -v ip="$MYIP" '$1 == "###" && $2 == ip { found = 1 } END { exit !found }' "$f" && return 0
    done
    return 1
}
if [ -n "$MYIP" ] && _licensed; then
echo -e "${NC}${GREEN}Permission Accepted...${NC}"
else
echo -e "${NC}${RED}Permission Denied!${NC}";
echo -e "${NC}${LIGHT}Fuck You!!"
exit 0
fi
clear
NUMBER_OF_CLIENTS=$(grep -c -E "^#\\$ " "/etc/xray/config.json")
	if [[ ${NUMBER_OF_CLIENTS} == '0' ]]; then
		clear
        echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
        echo -e "\\E[0;41;36m            Renew Shadowsocks           \E[0m"
        echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
		echo ""
		echo "You have no existing clients!"
		echo ""
		echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
        echo ""
        read -n 1 -s -r -p "Press any key to back on menu"
        m-ssws
        exit 1
	fi

	clear
	echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
    echo -e "\\E[0;41;36m            Renew Shadowsocks           \E[0m"
    echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
    echo ""
  	grep -E "^#\\$ " "/etc/xray/config.json" | cut -d ' ' -f 2-3 | column -t | sort | uniq
    echo ""
    echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
	read -rp "Input Username : " user
    if [ -z "$user" ]; then
    m-ssws
    exit 1
    else
    read -p "Expired (days): " masaaktif
    exp=$(grep -wE "^#\\$ $user" "/etc/xray/config.json" | cut -d ' ' -f 3 | sort -u | head -n1)
    # Validasi input: dulu `date -d "$exp"` dipanggil tanpa cek, sehingga user
    # yang tidak ada / tanggal rusak membuat hitungan exp4 kosong dan sed
    # menulis baris akun tanpa tanggal (akun jadi tidak pernah expired).
    if [ -z "$exp" ]; then
        echo -e "${RED}User $user tidak ditemukan.${NC}"
        read -n 1 -s -r -p "Press any key to back on menu"
        m-ssws
        exit 1
    fi
    if ! date -d "$exp" >/dev/null 2>&1; then
        echo -e "${RED}Tanggal kadaluarsa tidak valid: $exp${NC}"
        read -n 1 -s -r -p "Press any key to back on menu"
        m-ssws
        exit 1
    fi
    if ! [[ "$masaaktif" =~ ^[0-9]+$ ]] || [[ "$masaaktif" -le 0 ]]; then
        echo -e "${RED}Masukkan angka hari yang valid (>0).${NC}"
        read -n 1 -s -r -p "Press any key to back on menu"
        m-ssws
        exit 1
    fi
    now=$(date +%Y-%m-%d)
    d1=$(date -d "$exp" +%s)
    d2=$(date -d "$now" +%s)
    exp2=$(( (d1 - d2) / 86400 ))
    exp3=$(($exp2 + $masaaktif))
    exp4=$(date -d "$exp3 days" +"%Y-%m-%d")
# Helper lock mungkin belum terpasang (instalasi lama, atau
# ins-xray.sh versi lama). Tanpa fallback ini `xray_lock` menjadi
# command-not-found dan `|| exit 1` mematikan menu add/del akun.
if [ -r /usr/local/lib/vps-update/xray-lock.sh ]; then
    . /usr/local/lib/vps-update/xray-lock.sh
fi
command -v xray_lock   >/dev/null 2>&1 || xray_lock()   { return 0; }
command -v xray_unlock >/dev/null 2>&1 || xray_unlock() { return 0; }
xray_lock 30 || exit 1

    # Backup sebelum menulis: dulu renew tidak punya salinan sama sekali.
    BACKUP_LAST="/etc/xray/config.json.bak.$(date +%Y%m%d%H%M%S)"
    cp -a /etc/xray/config.json "$BACKUP_LAST" 2>/dev/null

    # `$user` dipakai sebagai pola regex sed. Escape agar nama berisi
    # karakter khusus (mis. `.` atau `[`) tidak menghapus baris akun lain.
    _user_re=$(printf '%s' "$user" | sed 's/[][\\.^$*+?(){}|]/\\&/g')
    sed -i "/^#\\\$ ${_user_re}/c\\#$ $user $exp4" /etc/xray/config.json

    # Lepas lock SEBELUM validasi/restart: xray -test membaca config dan
    # restart butuh waktu; menahan lock selama itu memblokir cron auto-lock.
    xray_unlock 2>/dev/null || true

    # Validasi SEBELUM restart: hasil sed yang rusak tidak boleh mematikan xray.
    if command -v xray >/dev/null 2>&1 && ! xray -test -config /etc/xray/config.json >/dev/null 2>&1; then
        echo -e "${RED}config.json tidak valid — perubahan dibatalkan.${NC}"
        [ -f "$BACKUP_LAST" ] && cp -f "$BACKUP_LAST" /etc/xray/config.json
        read -n 1 -s -r -p "Press any key to back on menu"
        m-ssws
        exit 1
    fi

    systemctl restart xray > /dev/null 2>&1
    clear
    echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
    echo " Shadowsocks Account Was Successfully Renewed"
    echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
    echo ""
    echo " Client Name : $user"
    echo " Expired On  : $exp4"
    echo ""
    echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
    echo ""
    read -n 1 -s -r -p "Press any key to back on menu"
    m-ssws
    exit 0
    fi
