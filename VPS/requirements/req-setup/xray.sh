#!/bin/bash
#BENJAMINWICKMAN
#TOKOMARD

# Warna
Green="\033[0;32m"
Yellow="\033[1;33m"
Red="\033[0;31m"
NC="\033[0m"

# Versi Xray bisa ditimpa: XRAY_VERSION=v26.11.9 ./xray.sh
# BUG LAMA: dipaku ke 1.8.4 (2023) yang sudah EOL tanpa patch keamanan.
XRAY_VERSION="${XRAY_VERSION:-v26.11.9}"

clear
echo -e "${Yellow}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${Green}       🚀 Installing Xray ${XRAY_VERSION:-v26.11.9}        ${NC}"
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

# Download Xray — unduh ke temp, verifikasi, baru pasang.
# Dulu `wget -q <url>` tanpa cek: 404/koneksi putus -> zip rusak/kosong,
# `unzip` gagal, lalu `install -m 755 xray` memasang file yang tidak ada.
#
# Versi bisa ditimpa: XRAY_VERSION=v26.11.9 ./xray.sh
XRAY_ZIP="Xray-linux-64.zip"
rm -f "$XRAY_ZIP"
if ! curl -fsSL --connect-timeout 10 --max-time 120 -o "$XRAY_ZIP" \
      "https://github.com/XTLS/Xray-core/releases/download/${XRAY_VERSION}/Xray-linux-64.zip"; then
    echo -e "${Red}[✗] Gagal mengunduh Xray. Periksa koneksi/DNS.${NC}" >&2
    exit 1
fi
if [ ! -s "$XRAY_ZIP" ] || ! unzip -tqq "$XRAY_ZIP" >/dev/null 2>&1; then
    echo -e "${Red}[✗] Arsip Xray tidak valid (bukan zip). Dibatalkan.${NC}" >&2
    rm -f "$XRAY_ZIP"
    exit 1
fi

# Verifikasi checksum resmi (fail-closed). Format .dgst: "SHA2-256= <hex>".
if curl -fsSL --connect-timeout 10 --max-time 30 -o "Xray-linux-64.zip.dgst" \
      "https://github.com/XTLS/Xray-core/releases/download/${XRAY_VERSION}/Xray-linux-64.zip.dgst" 2>/dev/null; then
    _want="$(sed -n 's/^SHA2-256=[[:space:]]*//p' "Xray-linux-64.zip.dgst" | head -1 | tr -d '[:space:]')"
    _got="$(sha256sum "$XRAY_ZIP" | awk '{print $1}')"
    if [ -n "$_want" ] && [ "$_want" != "$_got" ]; then
        echo -e "${Red}[✗] Checksum Xray TIDAK COCOK. Dibatalkan.${NC}" >&2
        echo "   want=$_want" >&2
        echo "   got =$_got" >&2
        rm -f "$XRAY_ZIP" "Xray-linux-64.zip.dgst"
        exit 1
    fi
    rm -f "Xray-linux-64.zip.dgst"
else
    echo -e "${Red}[✗] File checksum tidak tersedia — unduhan dibatalkan.${NC}" >&2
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
# BUG LAMA: `systemctl enable/start xray` dipanggil padahal unit file di atas
# masih dikomentari. Bila unit belum ada (skrip ini jalan sebelum ins-xray.sh),
# perintah gagal diam-diam. Cek dulu, laporkan, jangan lanjut buta.
if [ -f /etc/systemd/system/xray.service ] || systemctl list-unit-files xray.service >/dev/null 2>&1; then
    systemctl enable xray && systemctl restart xray \
        || echo -e "${Red}[ BENJAMIN ] xray.service ada tapi gagal di-enable/start.${NC}"
else
    echo -e "${Red}[ BENJAMIN ] xray.service BELUM ADA — enable/start dilewati.${NC}"
    echo -e "${Red}             Unit dibuat oleh ins-xray.sh; jalankan itu lebih dulu.${NC}"
fi

# Tampilkan versi
echo -e "${Green}[✓] Xray installed successfully!${NC}"
xray version

echo -e "${Yellow}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${Green} ✅ Done! Please configure your /etc/xray/config.json${NC}"
echo -e "${Yellow}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
