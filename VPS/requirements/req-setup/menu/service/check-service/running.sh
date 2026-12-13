#!/bin/bash
#tokomard

GREEN='\033[0;32m'
PURPLE='\033[0;35m'
CYAN='\033[0;36m'
BGreen='\e[1;32m'
BYellow='\e[1;33m'
BBlue='\e[1;34m'
BPurple='\e[1;35m'
NC='\033[0m'
yl='\e[32;1m'
bl='\e[36;1m'
gl='\e[32;1m'
rd='\e[31;1m'
mg='\e[0;95m'
blu='\e[34m'
op='\e[35m'
or='\033[1;33m'
bd='\e[1m'
color1='\e[031;1m'
color2='\e[34;1m'
color3='\e[0m'

# Getting IP Validation
# Dulu blok ini memanggil `curl -v https://google.com` hanya untuk membaca
# header Date, lalu hasilnya disimpan ke $biji yang TIDAK PERNAH dipakai.
# Efeknya: menu "running" menggantung beberapa detik tanpa alasan.
# Jam sistem sendiri sudah disinkronkan systemd-timesyncd, jadi dibuang.

#########################

red='\e[1;31m'
green='\e[1;32m'
NC='\e[0m'
green() { echo -e "\\033[32;1m${*}\\033[0m"; }
red() { echo -e "\\033[31;1m${*}\\033[0m"; }
# `PERMISSION` adalah fungsi milik menu.sh. running.sh dipanggil sebagai
# program terpisah dari m-system.sh, jadi fungsi itu TIDAK ada di sini ->
# bash mencetak "PERMISSION: command not found" setiap kali menu dibuka.
# Gerbang lisensi sudah dijalankan menu.sh, jadi panggilan ini dibuang.
clear

# GETTING OS INFORMATION
source /etc/os-release
Versi_OS=$VERSION
ver=$VERSION_ID
Tipe=$NAME
URL_SUPPORT=$HOME_URL
basedong=$ID

# VPS ISP INFORMATION
# (baris `echo -e "$ITAM"` dihapus: $ITAM tidak pernah didefinisikan)
# Timeout wajib: menu "running" dulu bisa menggantung >30 detik kalau
# ifconfig.me / ipinfo.io lambat atau diblokir (sering di VPS ID).
MYIP=$(curl -s --connect-timeout 5 --max-time 8 ifconfig.me 2>/dev/null)
[ -z "$MYIP" ] && MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
# Token ipinfo opsional — set IPINFO_TOKEN di environment atau /etc/xray/.ipinfo_token.
if [ -z "${IPINFO_TOKEN:-}" ] && [ -r /etc/xray/.ipinfo_token ]; then
    IPINFO_TOKEN="$(tr -d '[:space:]' < /etc/xray/.ipinfo_token)"
fi
if [ -n "${IPINFO_TOKEN:-}" ]; then
    REGION=$( curl -s --connect-timeout 5 --max-time 8 "ipinfo.io/region?token=${IPINFO_TOKEN}" 2>/dev/null )
    CITY=$( curl -s --connect-timeout 5 --max-time 8 "ipinfo.io/city?token=${IPINFO_TOKEN}" 2>/dev/null )
else
    REGION=$( curl -s --connect-timeout 5 --max-time 8 ipinfo.io/region 2>/dev/null )
    CITY=$( curl -s --connect-timeout 5 --max-time 8 ipinfo.io/city 2>/dev/null )
fi

# CHEK STATUS
# Status service: JANGAN parsing `systemctl status | grep Active`.
#   - Output systemctl dilokalkan (LANG=id_ID -> "Aktif: aktif (running)"),
#     sehingga `grep Active` kosong dan semua status tampil "Not Running".
#   - `/etc/init.d/xxx status` sama sekali tidak pernah mencetak kata "Active"
#     (Debian: "* sshd is running"), jadi ssh/cron/vnstat/fail2ban/stunnel
#     SELALU merah walau service-nya hidup.
# Pakai `systemctl is-active` yang keluarannya stabil: active/inactive/failed.
svc_state() {
    # $1 = nama unit systemd ATAU path init script
    local name="$1" out
    if [[ "$name" == /* ]]; then
        name="$(basename "$name")"
        case "$name" in
            ssh) name="ssh" ;;
            sshd) name="ssh" ;;
        esac
    fi
    out="$(systemctl is-active "$name" 2>/dev/null)"
    [ -z "$out" ] && out="$(systemctl is-active "${name}.service" 2>/dev/null)"
    printf '%s' "$out"
}

# Enam baris di bawah dulu memanggil `svc_state xray` terpisah, padahal
# keenamnya menanyakan unit yang SAMA -> 6x fork systemctl tiap buka menu.
# Cukup satu panggilan, lalu salin ke variabel tampilan.
_xray_state="$(svc_state xray)"
tls_v2ray_status="$_xray_state"
vless_tls_v2ray_status="$_xray_state"
nontls_v2ray_status="$_xray_state"
vless_nontls_v2ray_status="$_xray_state"
trojan_server="$_xray_state"
shadowsocks="$_xray_state"
dropbear_status=$(svc_state dropbear)
wstls=$(svc_state ws-stunnel)
stunnel_service=$(svc_state stunnel4)
ssh_service=$(svc_state ssh)
vnstat_service=$(svc_state vnstat)
cron_service=$(svc_state cron)
fail2ban_service=$(svc_state fail2ban)
wsdrop=$(svc_state ws-dropbear)

# COLOR VALIDATION
RED='\033[0;31m'
NC='\033[0m'
GREEN='\033[0;32m'
ORANGE='\033[0;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
CYAN='\033[0;36m'
LIGHT='\033[0;37m'
clear

# STATUS SERVICE OPENVPN
# $oovpn tidak pernah didefinisikan di file ini -> selalu "Not Running".
# Pakai status systemd langsung, sama seperti service lain.
oovpn=$(systemctl is-active openvpn@server 2>/dev/null || systemctl is-active openvpn 2>/dev/null)
if [[ $oovpn == "active" ]]; then
  status_openvpn=" ${GREEN}Running ${NC}( No Error )"
else
  status_openvpn="${RED}  Not Running ${NC}  ( Error )"
fi

# STATUS SERVICE  SSH 
if [[ $ssh_service == "active" ]]; then 
   status_ssh=" ${GREEN}Running ${NC}( No Error )"
else
   status_ssh="${RED}  Not Running ${NC}  ( Error )"
fi

# STATUS SERVICE  SQUID
# $squid_service juga tidak pernah didefinisikan -> status selalu merah.
squid_service=$(systemctl is-active squid 2>/dev/null)
if [[ $squid_service == "active" ]]; then 
   status_squid=" ${GREEN}Running ${NC}( No Error )"
else
   status_squid="${RED}  Not Running ${NC}  ( Error )"
fi

# STATUS SERVICE  VNSTAT 
if [[ $vnstat_service == "active" ]]; then 
   status_vnstat=" ${GREEN}Running ${NC}( No Error )"
else
   status_vnstat="${RED}  Not Running ${NC}  ( Error )"
fi

# STATUS SERVICE  CRONS 
if [[ $cron_service == "active" ]]; then 
   status_cron=" ${GREEN}Running ${NC}( No Error )"
else
   status_cron="${RED}  Not Running ${NC}  ( Error )"
fi

# STATUS SERVICE  FAIL2BAN 
if [[ $fail2ban_service == "active" ]]; then 
   status_fail2ban=" ${GREEN}Running ${NC}( No Error )"
else
   status_fail2ban="${RED}  Not Running ${NC}  ( Error )"
fi

# STATUS SERVICE  TLS 
if [[ $tls_v2ray_status == "active" ]]; then 
   status_tls_v2ray=" ${GREEN}Running${NC} ( No Error )"
else
   status_tls_v2ray="${RED}  Not Running${NC}   ( Error )"
fi

# STATUS SERVICE NON TLS V2RAY
if [[ $nontls_v2ray_status == "active" ]]; then 
   status_nontls_v2ray=" ${GREEN}Running ${NC}( No Error )${NC}"
else
   status_nontls_v2ray="${RED}  Not Running ${NC}  ( Error )${NC}"
fi

# STATUS SERVICE VLESS HTTPS
if [[ $vless_tls_v2ray_status == "active" ]]; then
  status_tls_vless=" ${GREEN}Running${NC} ( No Error )"
else
  status_tls_vless="${RED}  Not Running ${NC}  ( Error )${NC}"
fi

# STATUS SERVICE VLESS HTTP
if [[ $vless_nontls_v2ray_status == "active" ]]; then
  status_nontls_vless=" ${GREEN}Running${NC} ( No Error )"
else
  status_nontls_vless="${RED}  Not Running ${NC}  ( Error )${NC}"
fi
# STATUS SERVICE TROJAN
if [[ $trojan_server == "active" ]]; then 
   status_virus_trojan=" ${GREEN}Running ${NC}( No Error )${NC}"
else
   status_virus_trojan="${RED}  Not Running ${NC}  ( Error )${NC}"
fi
# STATUS SERVICE DROPBEAR
if [[ $dropbear_status == "active" ]]; then 
   status_beruangjatuh=" ${GREEN}Running${NC} ( No Error )${NC}"
else
   status_beruangjatuh="${RED}  Not Running ${NC}  ( Error )${NC}"
fi

# STATUS SERVICE STUNNEL
if [[ $stunnel_service == "active" ]]; then 
   status_stunnel=" ${GREEN}Running ${NC}( No Error )"
else
   status_stunnel="${RED}  Not Running ${NC}  ( Error )}"
fi
# STATUS SERVICE WEBSOCKET TLS
if [[ $wstls == "active" ]]; then 
   swstls=" ${GREEN}Running ${NC}( No Error )${NC}"
else
   swstls="${RED}  Not Running ${NC}  ( Error )${NC}"
fi

# STATUS SERVICE WEBSOCKET DROPBEAR
if [[ $wsdrop == "active" ]]; then 
   swsdrop=" ${GREEN}Running ${NC}( No Error )${NC}"
else
   swsdrop="${RED}  Not Running ${NC}  ( Error )${NC}"
fi

# STATUS SHADOWSOCKS
if [[ $shadowsocks == "active" ]]; then 
   status_shadowsocks=" ${GREEN}Running ${NC}( No Error )${NC}"
else
   status_shadowsocks="${RED}  Not Running ${NC}  ( Error )${NC}"
fi



# TOTAL RAM
total_ram=` grep "MemTotal: " /proc/meminfo | awk '{ print $2}'`
totalram=$(($total_ram/1024))

# KERNEL TERBARU
kernelku=$(uname -r)

# DNS PATCH
#tipeos2=$(uname -m)
Name=$"Tokomard"
Exp=$"Lifetime"
# GETTING DOMAIN NAME
Domen="$(cat /etc/xray/domain 2>/dev/null)"
[ -n "$Domen" ] || Domen="(belum diset)"

echo -e "\e[1;31m"
echo " ███████╗██╗   ██╗██████╗ ███████╗███████╗██╗     ";
echo " ██╔════╝██║   ██║██╔══██╗██╔════╝██╔════╝██║     ";
echo " ███████╗██║   ██║██████╔╝█████╗  █████╗  ██║     ";
echo " ╚════██║██║   ██║██╔═══╝ ██╔══╝  ██╔══╝  ██║     ";
echo " ███████║╚██████╔╝██║     ███████╗███████╗███████╗";
echo " ╚══════╝ ╚═════╝ ╚═╝     ╚══════╝╚══════╝╚══════╝";
echo -e "\e[0m"
echo -e "\e[1;35m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\e[0m"
echo -e "\e[1;36m              🧠 SYSTEM INFORMATION 🧠           \e[0m"
echo -e "\e[1;35m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\e[0m"
echo -e "\e[1;33m Hostname     \e[0m: \e[1;37m${HOSTNAME:-$(hostname 2>/dev/null)}"
echo -e "\e[1;33m OS Name      \e[0m: \e[1;37m$Tipe"
echo -e "\e[1;33m Total RAM    \e[0m: \e[1;37m${totalram} MB"
echo -e "\e[1;33m Public IP    \e[0m: \e[1;37m$MYIP"
echo -e "\e[1;33m Domain       \e[0m: \e[1;37m$Domen"
echo -e "\e[1;35m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\e[0m"
echo -e "\e[1;36m         🔐 SUBSCRIPTION INFORMATION 🔐         \e[0m"
echo -e "\e[1;35m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\e[0m"
echo -e "\e[1;33m Client Name  \e[0m: \e[1;37m$Name"
echo -e "\e[1;33m Exp Script   \e[0m: \e[1;37m$Exp"
echo -e "\e[1;33m Version      \e[0m: \e[1;37m1.0"
echo -e "\e[1;35m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\e[0m"
echo -e "\e[1;36m          🛰️  SERVICE STATUS MONITOR 🛰️         \e[0m"
echo -e "\e[1;35m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\e[0m"
echo -e "\e[1;33m SSH / TUN             \e[0m: \e[1;32m$status_ssh"
echo -e "\e[1;33m Dropbear              \e[0m: \e[1;32m$status_beruangjatuh"
echo -e "\e[1;33m Stunnel4              \e[0m: \e[1;32m$status_stunnel"
echo -e "\e[1;33m Fail2Ban              \e[0m: \e[1;32m$status_fail2ban"
echo -e "\e[1;33m Crons                 \e[0m: \e[1;32m$status_cron"
echo -e "\e[1;33m Vnstat                \e[0m: \e[1;32m$status_vnstat"
echo -e "\e[1;33m XRAYS Vmess TLS       \e[0m: \e[1;32m$status_tls_v2ray"
echo -e "\e[1;33m XRAYS Vmess None TLS  \e[0m: \e[1;32m$status_nontls_v2ray"
echo -e "\e[1;33m XRAYS Vless TLS       \e[0m: \e[1;32m$status_tls_vless"
echo -e "\e[1;33m XRAYS Vless None TLS  \e[0m: \e[1;32m$status_nontls_vless"
echo -e "\e[1;33m XRAYS Trojan          \e[0m: \e[1;32m$status_virus_trojan"
echo -e "\e[1;33m Shadowsocks           \e[0m: \e[1;32m$status_shadowsocks"
echo -e "\e[1;33m Websocket TLS         \e[0m: \e[1;32m$swstls"
echo -e "\e[1;33m Websocket None TLS    \e[0m: \e[1;32m$swsdrop"
echo -e "\e[1;35m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\e[0m"
echo -e "\e[1;36m 🔗 Telegram: t.me/MrZodoxVpython | Elite Panel  \e[0m"
echo -e "\e[1;35m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\e[0m"
read -n 1 -s -r -p "Press any key to back on menu"
menu
