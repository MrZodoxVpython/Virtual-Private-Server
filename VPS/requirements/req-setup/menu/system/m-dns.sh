#!/bin/bash
# =========================================
# Auther  : benjamin-dev
# =========================================
#tokomard
#benjaminwickman

RED='\033[0;31m'
NC='\033[0m'
GREEN='\033[0;32m'
ORANGE='\033[0;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
CYAN='\033[0;36m'
LIGHT='\033[0;37m'
y="\033[0;1;37m"
wh="\033[0m"
# Getting
# MYIP tidak dipakai di script ini; dulu tetap memanggil jaringan
# (wget -qO- ...) yang menambah latensi/timeout. Ambil dari cache lokal saja.
MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
echo "Checking VPS"
clear
echo -e "\e[33m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "$y            DNS CHANGER$wh"
echo -e "\e[33m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
dnsfile="/root/dns"
if test -f "$dnsfile"; then
udns=$(cat /root/dns)
echo -e ""
echo -e "Active DNS : $udns"
fi
echo -e ""
echo -e " [\e[36m•1\e[0m] CHANGE DNS"
echo -e " [\e[36m•2\e[0m] Reset DNS To Default"
echo -e ""
echo -e "\e[1;34m 0 BACK TO MENU \e[0m"
echo -e ""
read -p "Select From Options [ 1 - 2 ] or 0 Back To Menu :  " dns
echo -e ""
echo -e "\e[33m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
case $dns in
1)
clear
echo ""
read -p "Please Insert DNS : " dns1
if [ -z "$dns1" ]; then
echo ""
echo "Please Insert DNS !"
sleep 1
clear
m-dns
fi
# Validasi: $dns1 ditulis ke resolv.conf. Tanpa cek, input seperti
# "8.8.8.8\nnameserver 1.1.1.1" menyisipkan baris tambahan, dan teks
# sembarang membuat resolusi DNS VPS mati total (semua service ikut gagal).
if ! [[ "$dns1" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] \
   || ! awk -F. '{for(i=1;i<=4;i++) if($i>255) exit 1}' <<<"$dns1"; then
    echo "❌ Alamat DNS tidak valid (contoh: 8.8.8.8)."
    sleep 1
    clear
    m-dns
fi

# `rm /etc/resolv.conf` berbahaya: di banyak image Debian/Ubuntu file itu
# SYMLINK ke /run/resolvconf/resolv.conf atau dikelola systemd-resolved.
# Menghapusnya membuat resolusi DNS mati sampai reboot. Tulis isinya saja.
if [ -L /etc/resolv.conf ]; then
    # symlink: tulis ke target agar tidak merusak manajemen resolver
    _target="$(readlink -f /etc/resolv.conf)"
    printf 'nameserver %s\n' "$dns1" > "$_target" 2>/dev/null \
        || printf 'nameserver %s\n' "$dns1" > /etc/resolv.conf
else
    printf 'nameserver %s\n' "$dns1" > /etc/resolv.conf
fi

# /etc/resolvconf/... hanya ada bila paket resolvconf terpasang.
if [ -d /etc/resolvconf/resolv.conf.d ]; then
    printf 'nameserver %s\n' "$dns1" > /etc/resolvconf/resolv.conf.d/head
    systemctl restart resolvconf.service 2>/dev/null || true
fi

echo "$dns1" > /root/dns
echo ""
echo -e "\e[032;1mDNS $dns1 sucessfully insert in VPS\e[0m"
echo ""
cat /etc/resolv.conf
sleep 1
clear
m-dns
;;
2)
clear
echo ""
read -p "Reset To Default DNS [Y/N]: " -e answer
if [ "$answer" = 'y' ] || [ "$answer" = 'Y' ]; then
rm -f /root/dns
echo ""
echo -e "[ ${GREEN}INFO${NC} ] Delete Resolv.conf DNS"
if [ -L /etc/resolv.conf ]; then
    _target="$(readlink -f /etc/resolv.conf)"
    printf 'nameserver 8.8.8.8\n' > "$_target" 2>/dev/null \
        || printf 'nameserver 8.8.8.8\n' > /etc/resolv.conf
else
    printf 'nameserver 8.8.8.8\n' > /etc/resolv.conf
fi
sleep 1
if [ -d /etc/resolvconf/resolv.conf.d ]; then
    echo -e "[ ${GREEN}INFO${NC} ] Delete Resolv.conf.d/head DNS"
    printf 'nameserver 8.8.8.8\n' > /etc/resolvconf/resolv.conf.d/head
    systemctl restart resolvconf.service 2>/dev/null || true
fi
sleep 1
else if [ "$answer" = 'n' ] || [ "$answer" = 'N' ]; then
echo -e ""
echo -e "[ ${GREEN}INFO${NC} ]  Operation Cancelled By User"
sleep 1
fi
fi
clear
m-dns
;;
0)
clear
m-system
;;
*)
echo "Please enter an correct number"
clear
m-dns
;;
esac
