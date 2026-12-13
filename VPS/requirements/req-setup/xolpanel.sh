#!/bin/bash

# Bersihkan file lama
rm -f xolpanel.sh

# Update & upgrade sistem
apt update -y && apt upgrade -y

# Instalasi dependensi utama
apt install -y python3 python3-pip git unzip wget

# Download xolpanel
echo "Mengunduh xolpanel.zip..."
cd /root || exit 1
# Dulu `wget -q <url>` tanpa -O dan tanpa cek isi:
#  - kalau sudah ada xolpanel.zip lama, wget menimpanya / memakai nama .1
#  - respons 404 tetap ditulis sebagai file, lalu `unzip` gagal tanpa sebab jelas
rm -f /root/xolpanel.zip /root/xolpanel.zip.1
if ! curl -fsSL --connect-timeout 10 --max-time 120 \
        -o /root/xolpanel.zip \
        "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xolpanel.zip"; then
    echo "Gagal mengunduh xolpanel.zip! Periksa koneksi internet atau URL."
    exit 1
fi

# Verifikasi apakah file berhasil diunduh dan benar-benar arsip zip
if [ ! -s /root/xolpanel.zip ]; then
    echo "Gagal mengunduh xolpanel.zip (file kosong)!"
    exit 1
fi
if ! unzip -tqq /root/xolpanel.zip >/dev/null 2>&1; then
    echo "xolpanel.zip rusak / bukan arsip zip yang valid."
    rm -f /root/xolpanel.zip
    exit 1
fi

# Ekstrak xolpanel
rm -rf /root/xolpanel
unzip -o /root/xolpanel.zip -d /root > /dev/null 2>&1
if [ ! -d /root/xolpanel ]; then
    echo "Gagal mengekstrak xolpanel.zip!"
    exit 1
fi
rm -f /root/xolpanel.zip

# Instalasi requirements Python
if [ ! -f /root/xolpanel/requirements.txt ]; then
    echo "requirements.txt tidak ada di dalam xolpanel.zip — instalasi dibatalkan."
    exit 1
fi
pip3 install -r /root/xolpanel/requirements.txt || echo "WARN: sebagian dependensi Python gagal dipasang"
pip3 install pillow

# Input konfigurasi dari pengguna
echo "=== XolPanel Registration ==="
read -e -p "[*] Input your Bot Token       : " bottoken
read -e -p "[*] Input Your Telegram ID     : " tokomard
read -e -p "[*] Input Your Subdomain       : " domain

# Simpan ke file konfigurasi
mkdir -p /root/xolpanel
chmod 700 /root/xolpanel
cat > /root/xolpanel/var.txt <<EOF
BOT_TOKEN="$bottoken"
ADMIN="$tokomard"
DOMAIN="$domain"
EOF
chmod 600 /root/xolpanel/var.txt

clear
echo "Konfigurasi berhasil disimpan!"
echo -e "==============================="
echo "Bot Token     : ${bottoken:0:8}…(disembunyikan)"
echo "Telegram ID   : $tokomard"
echo "Subdomain     : $domain"
echo -e "==============================="
echo "Setting selesai. Menunggu 10 detik..."
sleep 10

# Buat systemd service
cat > /etc/systemd/system/xolpanel.service << EOF
[Unit]
Description=Simple XolPanel - @XolPanel
After=network.target

[Service]
WorkingDirectory=/root
ExecStart=/usr/bin/python3 -m xolpanel
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

# Reload systemd dan mulai service
systemctl daemon-reexec
systemctl daemon-reload
systemctl enable xolpanel
systemctl start xolpanel
systemctl status xolpanel --no-pager --lines=0

# Verifikasi apakah service berjalan
if systemctl is-active --quiet xolpanel; then
    echo "✅ XolPanel berhasil dijalankan!"
else
    echo "❌ Gagal menjalankan XolPanel. Silakan cek log dengan: journalctl -u xolpanel -f"
fi

# Informasi akhir
clear
echo -e "==============================================="
echo "        ✅ CREATED BY BENJAMIN-TOKOMARD-DEV"
echo "✅ Instalasi selesai, ketik /menu pada bot Telegram Anda"
echo -e "==============================================="

# Prompt untuk reboot (jangan paksa reboot; user mungkin masih butuh sesi ini)
read -n 1 -s -r -p "Tekan sembarang tombol untuk keluar (reboot manual bila perlu)"
clear
echo "Instalasi selesai. Jalankan 'reboot' saat siap."
