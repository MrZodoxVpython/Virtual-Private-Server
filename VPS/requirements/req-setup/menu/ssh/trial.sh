#!/bin/bash

# MYIP tidak dipakai di script ini; dulu tetap memanggil jaringan
# (wget -qO- ...) yang menambah latensi/timeout. Ambil dari cache lokal saja.
MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
echo "Checking VPS"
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

clear
# BUG LAMA: `curl -sS ifconfig.me` tanpa timeout. Kalau DNS/jaringan lambat,
# script menggantung lama tepat setelah akun dibuat, dan kalau gagal `IP`
# kosong sehingga link config tercetak "http://:81/...". Sekarang ada
# timeout + fallback ke cache lokal.
IP=$(curl -sS --connect-timeout 5 --max-time 10 ifconfig.me 2>/dev/null)
if [ -z "$IP" ]; then
    IP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
fi
if [ -z "$IP" ]; then
    IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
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
sqd="$(cat ~/log-install.txt 2>/dev/null | grep -w "Squid" | cut -d: -f2)"
[ -n "$sqd" ] || sqd="3128"
# BUG LAMA: `ovpn` dan `ovpn2` memanggil `netstat` (paket net-tools belum
# tentu terpasang -> "command not found" muncul di layar) dan hasilnya tidak
# pernah dipakai di output akun. Dihapus.

# BUG LAMA: tiga baris Ohp* membaca "OHP SSH/DBear/OpenVPN" dari
# log-install.txt. Tidak ada script di repo ini yang pernah menulis baris
# itu, jadi nilainya selalu kosong, `cat` mencetak error ke layar, dan
# variabelnya sendiri tidak pernah dipakai di output akun. Dihapus.

Login=trial`</dev/urandom tr -dc X-Z0-9 | head -c4`
hari="1"
Pass=1
echo Ping Host
echo Create Akun: $Login
sleep 0.5
echo Setting Password: $Pass
sleep 0.5
clear
# BUG LAMA: hasil useradd tidak dicek. Kalau useradd gagal (nama
# sudah dipakai, tanggal kedaluwarsa tidak valid, dll) script tetap
# mencetak blok "SSH Account" seolah akun berhasil dibuat, padahal
# tidak ada user di sistem.
EXP_DATE="$(date -d "$hari days" +"%Y-%m-%d" 2>/dev/null)"
if ! useradd -e "$EXP_DATE" -s /bin/false -M "$Login" 2>/dev/null; then
    echo "Gagal membuat user $Login."
    read -n 1 -s -r -p "Press any key to back on menu"
    m-sshovpn
    exit 1
fi
exp="$(chage -l "$Login" 2>/dev/null | grep "Account expires" | awk -F": " '{print $2}')"
# BUG LAMA: hasil passwd tidak dicek. Kalau password ditolak, akun tetap
# ada tanpa password yang bisa dipakai dan output tetap dicetak.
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
echo -e "\E[0;41;36m            TRIAL SSH              \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Username   : $Login"
echo -e "Password   : $Pass"
echo -e "Expired On : $exp"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "IP         : $IP"
echo -e "Host       : $domen"
# BUG LAMA: baris Dropbear tidak pernah dicetak, padahal port 143/109/
# 110/69 dibuka ssh-vpn.sh. User tidak tahu harus connect ke port mana.
echo -e "OpenSSH    : $opensh"
echo -e "Dropbear   : $db"
echo -e "SSH WS     : $portsshws"
echo -e "SSH SSL WS : $wsssl"
echo -e "SSL/TLS    :$ssl"
echo -e "UDPGW      : 7100-7900"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Payload WSS"
echo -e "GET wss://isi_bug_disini HTTP/1.1[crlf]Host: ${domen}[crlf]Upgrade: websocket[crlf][crlf]"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Payload WS"
echo -e "GET / HTTP/1.1[crlf]Host: $domen[crlf]Upgrade: websocket[crlf][crlf]"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"

else

echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[0;41;36m            TRIAL SSH              \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Username   : $Login"
echo -e "Password   : $Pass"
echo -e "Expired On : $exp"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "IP         : $IP"
echo -e "Host       : $domen"
# BUG LAMA: baris Dropbear tidak pernah dicetak, padahal port 143/109/
# 110/69 dibuka ssh-vpn.sh. User tidak tahu harus connect ke port mana.
echo -e "OpenSSH    : $opensh"
echo -e "Dropbear   : $db"
echo -e "SSH WS     : $portsshws"
echo -e "SSH SSL WS : $wsssl"
echo -e "SSL/TLS    :$ssl"
echo -e "UDPGW      : 7100-7900"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Payload WSS"
echo -e "GET wss://isi_bug_disini HTTP/1.1[crlf]Host: ${domen}[crlf]Upgrade: websocket[crlf][crlf]"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Payload WS"
echo -e "GET / HTTP/1.1[crlf]Host: $domen[crlf]Upgrade: websocket[crlf][crlf]"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
fi
echo ""
read -n 1 -s -r -p "Press any key to back on menu"
m-sshovpn
