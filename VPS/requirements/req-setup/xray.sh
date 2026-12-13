#!/bin/bash
#BENJAMINWICKMAN
#TOKOMARD

# Warna
Green="\033[0;32m"
Yellow="\033[1;33m"
Red="\033[0;31m"
NC="\033[0m"

clear
echo -e "${Yellow}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${Green}       🚀 Installing Xray v1.8.4 (Go 1.21.0)        ${NC}"
echo -e "${Yellow}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

# Update & install dependencies
echo -e "${Yellow}[•] Updating packages and installing dependencies...${NC}"
apt update -y
apt install -y curl wget unzip tar ca-certificates
# php7.4-cli TIDAK ada di repo Debian/Ubuntu modern (EOL) -> `apt install`
# gagal dan, karena baris ini dulu dirantai, seluruh langkah berikutnya
# ikut bergantung pada hasilnya. PHP juga tidak dipakai oleh Xray.
# Kalau memang perlu PHP, pakai paket generik:
apt install -y php-cli 2>/dev/null || true

# Buat direktori sementara
cd /tmp || exit

# Download Xray 1.8.4 — unduh ke temp, verifikasi, baru pasang.
# Dulu `wget -q <url>` tanpa cek: 404/koneksi putus -> zip rusak/kosong,
# `unzip` gagal, lalu `install -m 755 xray` memasang file yang tidak ada.
XRAY_ZIP="Xray-linux-64.zip"
rm -f "$XRAY_ZIP"
if ! curl -fsSL --connect-timeout 10 --max-time 120 -o "$XRAY_ZIP" \
      "https://github.com/XTLS/Xray-core/releases/download/v1.8.4/Xray-linux-64.zip"; then
    echo -e "${Red}[✗] Gagal mengunduh Xray. Periksa koneksi/DNS.${NC}" >&2
    exit 1
fi
if [ ! -s "$XRAY_ZIP" ] || ! unzip -tqq "$XRAY_ZIP" >/dev/null 2>&1; then
    echo -e "${Red}[✗] Arsip Xray tidak valid (bukan zip). Dibatalkan.${NC}" >&2
    rm -f "$XRAY_ZIP"
    exit 1
fi

# Ekstrak dan install
echo -e "${Yellow}[•] Extracting Xray files...${NC}"
unzip -o "$XRAY_ZIP" >/dev/null 2>&1 || { echo -e "${Red}[✗] Ekstraksi gagal.${NC}" >&2; exit 1; }
for f in xray geoip.dat geosite.dat; do
    [ -f "$f" ] || { echo -e "${Red}[✗] File '$f' tidak ada di arsip.${NC}" >&2; exit 1; }
done
install -m 755 xray /usr/local/bin/xray
mkdir -p /usr/local/share/xray
install -m 644 geoip.dat /usr/local/share/xray/geoip.dat
install -m 644 geosite.dat /usr/local/share/xray/geosite.dat

# Buat folder konfigurasi
mkdir -p /etc/xray

# Buat file systemd
#echo -e "${Yellow}[•] Creating systemd service...${NC}"
#cat > /etc/systemd/system/xray.service <<EOF
#[Unit]
#Description=Xray Service
#After=network.target

#[Service]
#User=root
#ExecStart=/usr/local/bin/xray -config /etc/xray/config.json
#Restart=on-failure
#LimitNOFILE=65535

#[Install]
#WantedBy=multi-user.target
#EOF

# Reload systemd & aktifkan service
echo -e "${Yellow}[•] Enabling Xray service...${NC}"
touch /root/log-install.txt
mkdir -p /var/log/xray
touch /var/log/xray/access.log /var/log/xray/error.log
#chown -R nobody:nogroup /var/log/xray
systemctl daemon-reexec
systemctl daemon-reload
systemctl enable xray
systemctl start xray

# Tampilkan versi
echo -e "${Green}[✓] Xray installed successfully!${NC}"
xray version

echo -e "${Yellow}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${Green} ✅ Done! Please configure your /etc/xray/config.json${NC}"
echo -e "${Yellow}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
