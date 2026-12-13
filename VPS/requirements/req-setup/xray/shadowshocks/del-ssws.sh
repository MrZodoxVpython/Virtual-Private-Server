#!/bin/bash
#Benjamin-Dev

#==========================================
# Warna
RED='\033[0;31m'
NC='\033[0m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
LIGHT='\033[0;37m'
#==========================================

# Cek IP VPS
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
    echo -e "${NC}${RED}Permission Denied!${NC}"
    echo -e "${NC}${LIGHT}Fuck You!!"
    exit 0
fi

# Cek jumlah akun SS
NUMBER_OF_CLIENTS=$(grep -cE '^#\$ ' "/etc/xray/config.json")
if [[ ${NUMBER_OF_CLIENTS} == '0' ]]; then
    echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
    echo -e "\E[44;1;39m       Delete Sodosok Account      \E[0m"
    echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
    echo ""
    echo "You have no existing clients!"
    echo ""
    echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
    read -n 1 -s -r -p "Press any key to back on menu"
    m-ssws
    exit 0
fi

# Tampilkan daftar user unik
clear
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[44;1;39m       Delete Sodosok Account      \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo "  User       Expired  "
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
grep -E '^#\$ [a-zA-Z0-9_]+ [0-9]{4}-[0-9]{2}-[0-9]{2}$' /etc/xray/config.json \
    | awk '!seen[$2]++ { print $2, $3 }' | column -t | sort
echo ""
echo -e "  • [NOTE] Press any key to back on menu"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"

# Input username
read -rp "Input Username : " user
if [[ -z "$user" ]]; then
    m-ssws
    exit 0
fi

# Ambil SEMUA tanggal expired (ws & grpc bisa beda tanggal).
# Dulu hanya `head -n1`, sehingga blok dengan tanggal lain tidak terhapus
# dan akun tetap aktif walau sudah "dihapus".
exps=$(grep -E "^#\\$ ${user} [0-9]{4}-[0-9]{2}-[0-9]{2}$" /etc/xray/config.json | awk '{print $3}' | sort -u)

# Validasi jika tidak ditemukan
if [[ -z "$exps" ]]; then
    echo -e "${RED}User not found!${NC}"
    read -n 1 -s -r -p "Press any key to back on menu"
    m-ssws
    exit 0
fi

# Helper lock mungkin belum terpasang (instalasi lama, atau
# ins-xray.sh versi lama). Tanpa fallback ini `xray_lock` menjadi
# command-not-found dan `|| exit 1` mematikan menu add/del akun.
if [ -r /usr/local/lib/vps-update/xray-lock.sh ]; then
    . /usr/local/lib/vps-update/xray-lock.sh
fi
command -v xray_lock          >/dev/null 2>&1 || xray_lock()          { return 0; }
command -v xray_unlock        >/dev/null 2>&1 || xray_unlock()        { return 0; }
command -v xray_config_backup >/dev/null 2>&1 || xray_config_backup() { return 0; }
command -v xray_config_restart >/dev/null 2>&1 || xray_config_restart() { systemctl restart xray >/dev/null 2>&1; return 0; }

xray_lock 30 || exit 1
xray_config_backup || true

# Hapus semua entri akun berdasarkan tag + tanggal
while IFS= read -r _exp; do
    [[ -z "$_exp" ]] && continue
    sed -i "/^#\\$ ${user} ${_exp}/,/^},{/d" /etc/xray/config.json
done <<< "$exps"
xray_unlock 2>/dev/null || true

# Validasi sebelum restart: pola sed yang salah tidak boleh mematikan xray.
if ! xray_config_restart; then
    read -n 1 -s -r -p "Press any key to back on menu"
    m-ssws
    exit 1
fi

# Tampilkan konfirmasi
clear
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[44;1;39m       Delete Sodosok Account      \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "   • Account Deleted Successfully"
echo -e ""
echo -e "   • Client Name : $user"
echo -e "   • Expired On  : $exp"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
read -n 1 -s -r -p "Press any key to back on menu"
m-ssws
