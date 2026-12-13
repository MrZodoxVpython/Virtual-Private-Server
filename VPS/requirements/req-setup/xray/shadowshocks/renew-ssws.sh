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
    else
    read -p "Expired (days): " masaaktif
    exp=$(grep -wE "^#\\$ $user" "/etc/xray/config.json" | cut -d ' ' -f 3 | sort | uniq)
    now=$(date +%Y-%m-%d)
    d1=$(date -d "$exp" +%s)
    d2=$(date -d "$now" +%s)
    exp2=$(( (d1 - d2) / 86400 ))
    exp3=$(($exp2 + $masaaktif))
    exp4=`date -d "$exp3 days" +"%Y-%m-%d"`
    sed -i "/^#\\$ $user/c\\#$ $user $exp4" /etc/xray/config.json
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
    fi
