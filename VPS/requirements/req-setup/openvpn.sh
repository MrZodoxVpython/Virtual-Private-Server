#!/bin/bash
# =========================================
# Quick Setup | Script Setup Manager
# Edition : Stable Edition 1.0
# Author  : BENJAMIN-DEV
# (C) Copyright 2025
# =========================================
# tokomard

BGreen='\e[1;32m'
NC='\e[0m'

# --- fetch_file: unduh dengan verifikasi (fail-closed) ---
# Dulu `wget -O <path-sistem> <url>` tanpa cek: 404/koneksi putus menulis
# file kosong ke path sistem -> service gagal start.
fetch_file() {
    local url="$1" dest="$2" tmp rc=0
    tmp="$(mktemp)" || return 1
    if ! curl -fsSL --connect-timeout 10 --max-time 60 -o "$tmp" "$url"; then
        echo "ERROR: gagal unduh $url" >&2; rm -f "$tmp"; return 1
    fi
    if [ ! -s "$tmp" ]; then
        echo "ERROR: file kosong $url" >&2; rm -f "$tmp"; return 1
    fi
    if head -c 200 "$tmp" | grep -qiE '<!doctype|<html|404: not found'; then
        echo "ERROR: respons HTML/404 dari $url" >&2; rm -f "$tmp"; return 1
    fi
    mkdir -p "$(dirname "$dest")" || { rm -f "$tmp"; return 1; }
    install -m 644 "$tmp" "$dest" || rc=1
    rm -f "$tmp"
    return $rc
}

# --- init_restart: restart service init.d dengan cek keberadaan ---
# Dulu: `/etc/init.d/xxx restart >/dev/null 2>&1` lalu SELALU mencetak
# "[ ok ] Restarting xxx". Bila service tidak terpasang (mis. vnstat,
# fail2ban, stunnel4 pada image minimal), baris itu gagal tanpa suara
# tetapi laporan tetap "ok" -> instalasi terlihat sukses padahal tidak.
init_restart() {
    local svc="$1"
    if [ -x "/etc/init.d/$svc" ]; then
        if "/etc/init.d/$svc" restart >/dev/null 2>&1; then
            echo -e "[ ${BGreen}ok${NC} ] Restarting $svc"
        else
            echo -e "[ \033[33mWARN\033[0m ] $svc gagal restart"
        fi
    elif command -v systemctl >/dev/null 2>&1 && systemctl list-unit-files 2>/dev/null | grep -q "^${svc}\.service"; then
        if systemctl restart "$svc" >/dev/null 2>&1; then
            echo -e "[ ${BGreen}ok${NC} ] Restarting $svc (systemctl)"
        else
            echo -e "[ \033[33mWARN\033[0m ] $svc gagal restart"
        fi
    else
        echo -e "[ \033[33mSKIP\033[0m ] $svc tidak terpasang"
    fi
}

domain=$(cat /etc/xray/domain 2>/dev/null || true)
if [ -z "$domain" ]; then
    echo "ERROR: /etc/xray/domain kosong — jalankan setup domain dulu." >&2
    exit 1
fi
echo "$domain" > /root/domain
clear
# Ambil IP publik; kalau gagal, JANGAN lanjut dengan MYIP kosong
# (sed "s/xxxxxxxxx//g" akan mengosongkan config squid).
MYIP="$(curl -fsSL --connect-timeout 10 --max-time 20 https://ifconfig.co 2>/dev/null | tr -d '[:space:]')"
if ! printf '%s' "$MYIP" | grep -qE '^[0-9]{1,3}(\.[0-9]{1,3}){3}$'; then
    echo "ERROR: gagal mendapatkan IP publik (hasil: '${MYIP}')" >&2
    exit 1
fi
MYIP2="s/xxxxxxxxx/${MYIP}/g";

# // install squid for ubuntu 18/20
apt -y install squid3

# install squid for debian 11
sleep 1
echo "\e[1;32m Proses Download squid.. \e[0m"
apt -y install squid
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/squid3.conf" /etc/squid/squid.conf || { echo "ERROR: squid.conf gagal dipasang"; exit 1; }
sed -i "$MYIP2" /etc/squid/squid.conf

# // OpenVPN setup downloads
sleep 1
echo "\e[1;32m Proses Download OpenVPN.. \e[0m"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/vpn.sh" /root/vpn.sh || {
    echo "ERROR: vpn.sh gagal diunduh — OpenVPN tidak dipasang." >&2
    exit 1
}
chmod +x /root/vpn.sh || { echo "ERROR: /root/vpn.sh tidak bisa dieksekusi." >&2; exit 1; }

# Dulu hasil `( cd /root && ./vpn.sh )` TIDAK diperiksa: bila vpn.sh gagal
# (mis. easy-rsa error, iptables gagal), script tetap lanjut dan mencetak
# "ALL PROGRESS DONE" — instalasi rusak tapi terlihat sukses.
if ! ( cd /root && ./vpn.sh ); then
    echo "ERROR: vpn.sh gagal — instalasi OpenVPN tidak selesai." >&2
    echo "       Periksa output di atas sebelum menganggap VPS siap." >&2
    exit 1
fi

cd
chown -R www-data:www-data /home/vps/public_html 2>/dev/null || true
sleep 0.5
echo -e "$BGreen[SERVICE]$NC Restart All service SSH & OVPN"
# Label dulu tidak cocok dengan service yang di-restart ("Restarting cron"
# padahal `ssh`), dan status "ok" dicetak tanpa memeriksa hasil.
init_restart nginx
sleep 0.5
init_restart openvpn
sleep 0.5
init_restart ssh
sleep 0.5
init_restart dropbear
sleep 0.5
init_restart fail2ban
sleep 0.5
init_restart stunnel4
sleep 0.5
init_restart vnstat
sleep 0.5
init_restart squid
echo "=== ALL PROGRESS DONE BY BENJAMIN-DEV ==="
clear
echo ""
echo "=================================================================="  | tee -a log-install.txt
echo "=================================================================="  | tee -a log-install.txt
echo "   >>> Service & Port"  | tee -a log-install.txt
echo "   - OpenSSH                  : 22"  | tee -a log-install.txt
echo "   - OpenVPN                  : 1194"  | tee -a log-install.txt
echo "   - Squid Proxy              : 3128, 8000"  | tee -a log-install.txt
echo "   - SSH Websocket            : 80" | tee -a log-install.txt
echo "   - SSH SSL Websocket        : 443" | tee -a log-install.txt
echo "   - Stunnel4                 : 222, 777" | tee -a log-install.txt
echo "   - Dropbear                 : 109, 143" | tee -a log-install.txt
echo "   - Badvpn                   : 7100-7900" | tee -a log-install.txt
echo "   - Nginx                    : 81" | tee -a log-install.txt
echo "   - Vmess WS TLS             : 443" | tee -a log-install.txt
echo "   - Vless WS TLS             : 443" | tee -a log-install.txt
echo "   - Trojan WS TLS            : 443" | tee -a log-install.txt
echo "   - Shadowsocks WS TLS       : 443" | tee -a log-install.txt
echo "   - Vmess WS none TLS        : 80" | tee -a log-install.txt
echo "   - Vless WS none TLS        : 80" | tee -a log-install.txt
echo "   - Trojan WS none TLS       : 80" | tee -a log-install.txt
echo "   - Shadowsocks WS none TLS  : 80" | tee -a log-install.txt
echo "   - Vmess gRPC               : 443" | tee -a log-install.txt
echo "   - Vless gRPC               : 443" | tee -a log-install.txt
echo "   - Trojan gRPC              : 443" | tee -a log-install.txt
echo "   - Shadowsocks gRPC         : 443" | tee -a log-install.txt
echo ""
echo "=============================Contact==============================" | tee -a log-install.txt
echo "--------------------------BENJAMIN-DEV----------------------------" | tee -a log-install.txt
echo "-------------------------benjaminwickman--------------------------" | tee -a log-install.txt
echo "==================================================================" | tee -a log-install.txt
echo ""
echo ""
echo "" | tee -a log-install.txt
clear
rm -rf openvpn.sh
sleep 5
cd
clear

