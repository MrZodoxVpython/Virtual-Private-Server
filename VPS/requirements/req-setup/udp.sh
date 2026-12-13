#!/bin/bash
# Script UdpCustom 2025
# Script By BENJAMIN-TOKOMARD-DEV
# https://t.me/MrZodoxVpython
# =========================================
# Quick Setup | Script Setup Manager
# Edition : Stable Edition 1.0
# Auther  : BENJAMIN.WICKMAN
# mrzodoxvpython
# (C) Copyright 2025
# =========================================
# tokomard

BGreen='\e[1;32m'
NC='\e[0m'

# --- fetch_file: unduh dengan verifikasi (fail-closed) ---
fetch_file() {
    local url="$1" dest="$2" tmp rc=0
    tmp="$(mktemp)" || return 1
    if ! curl -fsSL --connect-timeout 10 --max-time 120 -o "$tmp" "$url"; then
        echo "ERROR: gagal unduh $url" >&2; rm -f "$tmp"; return 1
    fi
    if [ ! -s "$tmp" ]; then
        echo "ERROR: file kosong $url" >&2; rm -f "$tmp"; return 1
    fi
    if head -c 200 "$tmp" | grep -qiE '<!doctype|<html|404: not found'; then
        echo "ERROR: respons HTML/404 dari $url" >&2; rm -f "$tmp"; return 1
    fi
    mkdir -p "$(dirname "$dest")" || { rm -f "$tmp"; return 1; }
    install -m 755 "$tmp" "$dest" || rc=1
    rm -f "$tmp"
    return $rc
}

cd

# Jangan hapus binary sistem sebelum pengganti berhasil diunduh.
# Dulu `rm -rf /usr/bin/usernew` dst. dijalankan lebih dulu; kalau unduhan
# gagal, perintah usernew/trial hilang sampai reinstall manual.
rm -rf slowdns.sh
rm -rf udp.sh
rm -rf vpn.sh
rm -rf openvpn.sh
rm -rf log-install.txt

echo "\e[1;32m Update Menu.. \e[0m"
sleep 1
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/usernew.sh" /usr/bin/usernew || echo "WARN: usernew gagal diunduh (binary lama dipertahankan)"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/trial.sh" /usr/bin/trial || echo "WARN: trial gagal diunduh (binary lama dipertahankan)"

echo "\e[1;32m Proses Download Script Slowdns.. \e[0m"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/slowdns.sh" /root/slowdns.sh && chmod +x /root/slowdns.sh && ( cd /root && ./slowdns.sh )
sleep 1

echo "\e[1;32m Proses Download Script OpenVPN.. \e[0m"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/openvpn.sh" /root/openvpn.sh && chmod +x /root/openvpn.sh && ( cd /root && ./openvpn.sh )
sleep 1
chmod +x /usr/bin/usernew
chmod +x /usr/bin/trial

rm -rf /root/udp
mkdir -p /root/udp

# install udp-custom
echo ""
sleep 1
echo "\e[1;32m Proses Download Script UdpCustom.... \e[0m"
sleep 1
clear
echo "\e[1;32m Checking Tool UdpCustom By BENJAMIN-DEV.. \e[0m"
sleep 1
clear
echo "\e[1;32m Success Checking Tool.... \e[0m"
sleep 1
clear
echo "\e[1;32m Please Waiting Proses Downloading Tools UdpCustom.. \e[0m"
sleep 1
clear
# Unduh ke temp dulu — kalau gagal, /root/udp lama tidak hancur.
if ! fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/udp-custom-linux-amd64" /root/udp/udp-custom.new; then
    echo "ERROR: udp-custom gagal diunduh — UdpCustom tidak dipasang." >&2
    exit 1
fi
# Verifikasi ini ELF, bukan HTML/teks
if ! head -c 4 /root/udp/udp-custom.new | grep -q $'\x7fELF'; then
    echo "ERROR: udp-custom bukan binary ELF yang valid." >&2
    rm -f /root/udp/udp-custom.new
    exit 1
fi
mv -f /root/udp/udp-custom.new /root/udp/udp-custom
chmod +x /root/udp/udp-custom
echo "=== Download complete ==="
clear

# install Config Default Udp
echo "=== UDP CONFIG DOWNLOADING ==="
sleep 1
echo "\e[1;32m Proses Download Script Config Default.. \e[0m"
sleep 1
clear
echo "\e[1;32m Checking Config Default By BENJAMIN-DEV.. \e[0m"
sleep 1
clear
echo "\e[1;32m Success Checking Config Default Tools.. \e[0m"
sleep 1
clear
echo "\e[1;32m Please Waiting Proses Downloading Default Config UdpCustom.. \e[0m"
sleep 1
clear
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/config.json" /root/udp/config.json || echo "WARN: config.json gagal diunduh"
chmod 644 /root/udp/config.json

if [ -z "$1" ]; then
cat <<EOF > /etc/systemd/system/udp-custom.service
[Unit] 
Description=config UDP Custom by BENJAMIN-DEV

[Service]
User=root
Type=simple
ExecStart=/root/udp/udp-custom server
WorkingDirectory=/root/udp/
Restart=always
RestartSec=2s

[Install]
WantedBy=default.target
EOF
else
cat <<EOF > /etc/systemd/system/udp-custom.service
[Unit]
Description=UDP Custom by BENJAMIN-DEV

[Service]
User=root
Type=simple
ExecStart=/root/udp/udp-custom server -exclude $1
WorkingDirectory=/root/udp/
Restart=always
RestartSec=2s

[Install]
WantedBy=default.target
EOF
fi

echo start service udp-custom
systemctl start udp-custom &>/dev/null

echo enable service udp-custom
systemctl enable udp-custom &>/dev/null

echo ""
sleep 0.5
clear
cd
rm -rf udp.sh
rm -rf slowdns.sh
echo -e "\e[1;32m benjamin-dev-notification: reboot diperlukan agar perubahan aktif \e[0m"
read -rp "Reboot sekarang? [y/N]: " _rb
if [[ "$_rb" =~ ^[yY]$ ]]; then
    echo "Rebooting..."
    sleep 2
    reboot
else
    echo "Reboot dilewati. Jalankan 'reboot' manual saat siap."
fi

