#!/bin/bash

# Warna (dulu tidak didefinisikan -> output literal "[ INFO ]")
green='\033[0;32m'
red='\033[0;31m'
NC='\033[0m'

# MYIP tidak dipakai di script ini; dulu tetap memanggil jaringan
# (wget -qO- ...) yang menambah latensi/timeout. Ambil dari cache lokal saja.
MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
echo "Checking VPS"
clear
# BUG LAMA: penanda "XRAY" tidak pernah ditulis ke /root/log-install.txt oleh
# script mana pun, jadi `cekray` selalu kosong dan cabang else selalu dipilih.
# Cabang else membaca /etc/v2ray/domain yang juga tidak dibuat installer
# (cf.sh hanya menulis /etc/xray/domain) -> `domainlama` kosong.
# Deteksi yang benar: lihat file domain yang benar-benar ada.
if [ -s /etc/xray/domain ]; then
    domainlama=$(cat /etc/xray/domain)
elif [ -s /etc/v2ray/domain ]; then
    domainlama=$(cat /etc/v2ray/domain)
else
    domainlama=$(cat /root/domain 2>/dev/null)
fi

clear
echo -e "[ ${green}INFO${NC} ] Start " 
sleep 0.5

# acme.sh wajib ada. Tanpa cek ini, seluruh blok di bawah gagal satu per satu
# dan script tetap mencetak "Renew cert done".
ACME="/root/.acme.sh/acme.sh"
if [ ! -x "$ACME" ]; then
    echo -e "[ ${red}ERROR${NC} ] $ACME tidak ditemukan."
    echo "   Pasang: curl https://get.acme.sh | sh -s email=admin@$domain"
    read -n 1 -s -r -p "Press any key to back on menu"
    m-domain
    exit 1
fi

systemctl stop nginx 2>/dev/null
domain=$(cut -d'=' -f2 /var/lib/ipvps.conf 2>/dev/null)
if [ -z "$domain" ]; then
    echo -e "[ ${red}ERROR${NC} ] Domain kosong di /var/lib/ipvps.conf."
    read -n 1 -s -r -p "Press any key to back on menu"
    m-domain
    exit 1
fi

# Port 80 harus bebas untuk --standalone. Dulu `$Cek` adalah nama PROSES dari
# lsof (mis. "nginx"), lalu dipakai sebagai nama unit systemctl -> kalau
# prosesnya bukan unit systemd, `systemctl stop` gagal dan acme tetap gagal.
# Sekarang: matikan unit yang dikenal, lalu cek ulang port 80.
for _u in nginx apache2 httpd; do
    systemctl is-active "$_u" >/dev/null 2>&1 && systemctl stop "$_u" 2>/dev/null
done
Cek=$(lsof -i:80 -t 2>/dev/null | head -1)
if [ -n "$Cek" ]; then
    echo -e "[ ${red}WARNING${NC} ] Port 80 masih dipakai PID $Cek ($(ps -p "$Cek" -o comm= 2>/dev/null))."
    echo "   Hentikan proses itu dulu, lalu ulangi renew."
    systemctl start nginx 2>/dev/null
    read -n 1 -s -r -p "Press any key to back on menu"
    m-domain
    exit 1
fi

echo -e "[ ${green}INFO${NC} ] Starting renew cert... " 
sleep 1
"$ACME" --set-default-ca --server letsencrypt >/dev/null 2>&1
if ! "$ACME" --issue -d "$domain" --standalone -k ec-256; then
    echo -e "[ ${red}ERROR${NC} ] Gagal menerbitkan sertifikat untuk $domain."
    echo "   Cek: DNS A record harus mengarah ke IP VPS ini dan port 80 terbuka."
    systemctl start nginx 2>/dev/null
    read -n 1 -s -r -p "Press any key to back on menu"
    m-domain
    exit 1
fi
if ! "$ACME" --installcert -d "$domain" \
        --fullchainpath /etc/xray/xray.crt \
        --keypath /etc/xray/xray.key --ecc; then
    echo -e "[ ${red}ERROR${NC} ] Sertifikat terbit tapi gagal dipasang ke /etc/xray."
    systemctl start nginx 2>/dev/null
    read -n 1 -s -r -p "Press any key to back on menu"
    m-domain
    exit 1
fi
echo -e "[ ${green}INFO${NC} ] Renew cert done... " 
echo "$domain" > /etc/xray/domain
echo "$domain" > /etc/v2ray/domain
systemctl restart nginx 2>/dev/null
systemctl restart xray 2>/dev/null
echo -e "[ ${green}INFO${NC} ] All finished... " 
echo ""
read -n 1 -s -r -p "Press any key to back on menu"
m-domain
