#!/bin/bash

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
sldomain=$(cat /root/nsdomain)
slkey=$(cat /etc/slowdns/server.pub)
clear
# BUG LAMA: cabang `else` membaca /etc/v2ray/domain, padahal cf.sh hanya
# menulis /etc/xray/domain. Penanda "XRAY" juga tidak pernah ditulis ke
# log-install.txt, jadi `cekray` selalu kosong -> selalu masuk cabang else
# -> `domen` kosong -> baris "Host :" di output akun trial kosong.
domen="$(cat /etc/xray/domain 2>/dev/null)"
[ -s /etc/xray/domain ] || domen="$(cat /etc/v2ray/domain 2>/dev/null)"
[ -n "$domen" ] || domen="$(cat /root/domain 2>/dev/null)"

# Port WS dari log-install.txt (ditulis insshws.sh) + fallback nilai bawaan
# supaya output akun tidak pernah menampilkan port kosong.
portsshws=`cat ~/log-install.txt 2>/dev/null | grep -w "SSH Websocket" | cut -d: -f2 | awk '{print $1}'`
[ -n "$portsshws" ] || portsshws=2095
wsssl=`cat /root/log-install.txt 2>/dev/null | grep -w "SSH SSL Websocket" | cut -d: -f2 | awk '{print $1}'`
[ -n "$wsssl" ] || wsssl=2096

echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[0;41;36m            SSH Account            \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
read -p "Username : " Login
read -p "Password : " Pass
read -p "Expired (hari): " masaaktif

# Validasi input: nilai ini diteruskan mentah ke useradd/passwd dan ke
# `date -d "$masaaktif days"`. Tanpa cek, username kosong / expired bukan
# angka menghasilkan akun dengan masa aktif salah atau useradd gagal.
if ! [[ "$Login" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; then
    echo "Username tidak valid (huruf kecil/angka/underscore, maks 32)."
    read -n 1 -s -r -p "Press any key to back on menu"
    m-sshovpn
    exit 1
fi
if [ -z "$Pass" ]; then
    echo "Password tidak boleh kosong."
    read -n 1 -s -r -p "Press any key to back on menu"
    m-sshovpn
    exit 1
fi
if ! [[ "$masaaktif" =~ ^[0-9]+$ ]] || [ "$masaaktif" -lt 1 ]; then
    echo "Expired harus angka hari >= 1."
    read -n 1 -s -r -p "Press any key to back on menu"
    m-sshovpn
    exit 1
fi
if getent passwd "$Login" >/dev/null 2>&1; then
    echo "Username $Login sudah ada."
    read -n 1 -s -r -p "Press any key to back on menu"
    m-sshovpn
    exit 1
fi

# Timeout wajib: tanpa ini, `usernew`/`trial` menggantung belasan detik
# (atau selamanya) kalau ifconfig.me lambat/diblokir, tepat setelah akun dibuat.
IP=$(curl -sS --connect-timeout 5 --max-time 10 ifconfig.me 2>/dev/null)
# Fallback: kalau ifconfig.me gagal, pakai IP dari cache lokal supaya
# config yang dicetak tidak berisi "IP : " kosong.
if [ -z "$IP" ]; then
    IP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
fi
# BUG LAMA: nilai di bawah diambil dari log-install.txt tanpa fallback.
# Kalau file itu tidak ada, `cat` mencetak error dan variabel kosong ->
# baris "OpenSSH :" di output akun trial kosong. Nilai bawaan di bawah
# sama dengan port yang benar-benar dibuka ssh-vpn.sh.
ossl=`cat /root/log-install.txt 2>/dev/null | grep -w "OpenVPN" | cut -f2 -d: | awk '{print $6}'`
[ -n "$ossl" ] || ossl=1194
opensh=`cat /root/log-install.txt 2>/dev/null | grep -w "OpenSSH" | cut -f2 -d: | awk '{print $1}'`
[ -n "$opensh" ] || opensh=22
# BUG LAMA: `awk '{print $1,$2}'` hanya mengambil dua port pertama, jadi
# daftar Dropbear tercetak "143, 109," dan port 110/69 hilang dari output
# akun. Ambil seluruh isi setelah titik dua, rapikan spasinya.
db=`cat /root/log-install.txt 2>/dev/null | grep -w "Dropbear" | cut -f2 -d: | sed 's/^ *//; s/ *$//'`
[ -n "$db" ] || db="143, 109, 110, 69"
ssl="$(cat ~/log-install.txt 2>/dev/null | grep -w "Stunnel4" | cut -d: -f2 | sed 's/^ *//; s/ *$//')"
[ -n "$ssl" ] || ssl="222, 777"
sqd="$(cat ~/log-install.txt 2>/dev/null | grep -w "Squid Proxy" | cut -d: -f2)"
[ -n "$sqd" ] || sqd="3128"
#ovpntcp="$(cat ~/log-install.txt | grep -w "OpenVPN TCP" | cut -d: -f2)"
#ovpnudp="$(cat ~/log-install.txt | grep -w "OpenVPN UDP" | cut -d: -f2)"
tcp="1194"
udp="2200"
# BUG LAMA: tiga baris Ohp* membaca "OHP SSH/DBear/OpenVPN" dari
# log-install.txt. Tidak ada script di repo ini yang pernah menulis baris
# itu, jadi nilainya selalu kosong, `cat` mencetak error ke layar, dan
# variabelnya sendiri tidak pernah dipakai di output akun. Dihapus.
# BUG LAMA: slowdns hanya dipasang oleh udp.sh, bukan oleh installer SSH.
# Kalau unit-nya tidak ada, setiap perintah di bawah mencetak
# "Unit client-slowdns.service not loaded" ke layar setiap akun dibuat.
# Semua dibungkam; kegagalan slowdns bukan alasan menggagalkan akun.
pkill slowdns-server 2>/dev/null
pkill slowdns-client 2>/dev/null
systemctl daemon-reload 2>/dev/null
systemctl stop client-slowdns 2>/dev/null
systemctl stop server-slowdns 2>/dev/null
systemctl enable client-slowdns 2>/dev/null
systemctl enable server-slowdns 2>/dev/null
systemctl start client-slowdns 2>/dev/null
systemctl start server-slowdns 2>/dev/null
systemctl restart client-slowdns 2>/dev/null
systemctl restart server-slowdns 2>/dev/null
sleep 1
clear
# BUG LAMA: hasil useradd tidak dicek. Kalau useradd gagal (nama
# sudah dipakai, tanggal kedaluwarsa tidak valid, dll) script tetap
# mencetak blok "SSH Account" seolah akun berhasil dibuat, padahal
# tidak ada user di sistem.
EXP_DATE="$(date -d "$masaaktif days" +"%Y-%m-%d" 2>/dev/null)"
if ! useradd -e "$EXP_DATE" -s /bin/false -M "$Login" 2>/dev/null; then
    echo "Gagal membuat user $Login."
    read -n 1 -s -r -p "Press any key to back on menu"
    m-sshovpn
    exit 1
fi
exp="$(chage -l "$Login" 2>/dev/null | grep "Account expires" | awk -F": " '{print $2}')"
# BUG LAMA: hasil passwd tidak dicek. Kalau password ditolak (mis. terlalu
# lemah atau PAM menolak), akun tetap ada tanpa password yang bisa dipakai
# dan output akun tetap dicetak seolah berhasil.
if ! printf '%s\n%s\n' "$Pass" "$Pass" | passwd "$Login" >/dev/null 2>&1; then
    echo "Gagal memasang password untuk $Login."
    userdel -r "$Login" >/dev/null 2>&1
    read -n 1 -s -r -p "Press any key to back on menu"
    m-sshovpn
    exit 1
fi
# BUG LAMA: deteksi websocket memakai `grep sshws`, padahal proses yang
# berjalan bernama "ws-dropbear" dan "ws-stunnel". Polanya tidak pernah
# cocok, jadi PID selalu kosong dan SEMUA akun dicetak lewat cabang else
# (tanpa blok Payload WSS). Deteksi sekarang lewat systemd, dengan
# fallback ke nama proses yang benar.
WS_ACTIVE=0
systemctl is-active --quiet ws-dropbear 2>/dev/null && WS_ACTIVE=1
systemctl is-active --quiet ws-stunnel 2>/dev/null && WS_ACTIVE=1
if [ "$WS_ACTIVE" -eq 0 ]; then
    pgrep -f 'ws-dropbear|ws-stunnel' >/dev/null 2>&1 && WS_ACTIVE=1
fi

if [ "$WS_ACTIVE" -eq 1 ]; then
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[0;41;36m            SSH Account            \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Username    : $Login"
echo -e "Password    : $Pass"
echo -e "Expired On  : $exp"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "IP          : $IP"
echo -e "Host        : $domen"
# BUG LAMA: baris Dropbear tidak pernah dicetak, padahal port 143/109/
# 110/69 dibuka ssh-vpn.sh. User tidak tahu harus connect ke port mana.
echo -e "OpenSSH     : $opensh"
echo -e "Dropbear    : $db"
echo -e "SSH WS      : $portsshws"
echo -e "SSH SSL WS  : $wsssl"
echo -e "SSL/TLS     :$ssl"
echo -e "UDPGW       : 7100-7900"
echo -e "UDP Custom  : 1-65350"
echo -e "Port NS     : ALL Port (22, 443, 143)"
echo -e "Nameserver  : $sldomain"
echo -e "Pubkey      : $slkey"
echo -e "Squid Proxy :$sqd"
echo -e "OpenVPN TCP : $tcp"
echo -e "OpenVPN UDP : $udp"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[0;41;36m         INFO UDP Custom            \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "$domen:1-65350@$Login:$Pass"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[0;41;36m          CONFIG OPENVPN            \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "OpenVPN TCP : http://$MYIP:81/client-tcp-$tcp.ovpn"
echo -e ""
echo -e "OpenVPN UDP : http://$MYIP:81/client-tcp-$udp.ovpn"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Payload WSS"
echo -e "
GET wss://isi_bug_disini_ttd_by_benjamin_tokomard_dev HTTP/1.1[crlf]Host: ${domen}[crlf]Upgrade: websocket[crlf][crlf]
"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Payload WS"
echo -e "
GET / HTTP/1.1[crlf]Host: $domen[crlf]Upgrade: websocket[crlf][crlf]
"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
else

echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[0;41;36m            SSH Account            \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Username    : $Login"
echo -e "Password    : $Pass"
echo -e "Expired On  : $exp"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "IP          : $IP"
echo -e "Host        : $domen"
# BUG LAMA: baris Dropbear tidak pernah dicetak, padahal port 143/109/
# 110/69 dibuka ssh-vpn.sh. User tidak tahu harus connect ke port mana.
echo -e "OpenSSH     : $opensh"
echo -e "Dropbear    : $db"
echo -e "SSH WS      : $portsshws"
echo -e "SSH SSL WS  : $wsssl"
echo -e "SSL/TLS     :$ssl"
echo -e "UDPGW       : 7100-7900"
echo -e "UDP Custom  : 1-65350"
echo -e "Port NS     : ALL Port (22, 443, 143)"
echo -e "Nameserver  : $sldomain"
echo -e "Pubkey      : $slkey"
echo -e "Squid Proxy :$sqd"
echo -e "OpenVPN TCP : $tcp"
echo -e "OpenVPN UDP : $udp"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[0;41;36m         INFO UDP Custom            \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "$domen:1-65350@$Login:$Pass"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[0;41;36m          CONFIG OPENVPN            \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "OpenVPN TCP : http://$MYIP:81/client-tcp-$tcp.ovpn"
echo -e ""
echo -e "OpenVPN UDP : http://$MYIP:81/client-tcp-$udp.ovpn"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Payload WSS"
echo -e "
GET wss://isi_bug_disini_ttdby_benjamin_dev HTTP/1.1[crlf]Host: ${domen}[crlf]Upgrade: websocket[crlf][crlf]
"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Payload WS"
echo -e "
GET / HTTP/1.1[crlf]Host: $domen[crlf]Upgrade: websocket[crlf][crlf]
"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
fi
echo ""
read -n 1 -s -r -p "Press any key to back on menu"
m-sshovpn

