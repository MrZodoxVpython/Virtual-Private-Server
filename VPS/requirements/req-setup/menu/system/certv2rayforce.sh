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

# BUG LAMA: penanda "XRAY" tidak pernah ditulis ke /root/log-install.txt,
# jadi `cekray` selalu kosong dan cabang else membaca /etc/v2ray/domain yang
# tidak pernah dibuat installer -> `domainlama` kosong.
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

ACME="/root/.acme.sh/acme.sh"
if [ ! -x "$ACME" ]; then
    echo -e "[ ${red}ERROR${NC} ] $ACME tidak ditemukan."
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

# Sama seperti certv2ray.sh: `$Cek` dari lsof adalah nama PROSES, bukan unit
# systemd. Matikan unit yang dikenal lalu pastikan port 80 benar-benar bebas.
for _u in nginx apache2 httpd; do
    systemctl is-active "$_u" >/dev/null 2>&1 && systemctl stop "$_u" 2>/dev/null
done
Cek=$(lsof -i:80 -t 2>/dev/null | head -1)
if [ -n "$Cek" ]; then
    echo -e "[ ${red}WARNING${NC} ] Port 80 masih dipakai PID $Cek ($(ps -p "$Cek" -o comm= 2>/dev/null))."
    systemctl start nginx 2>/dev/null
    read -n 1 -s -r -p "Press any key to back on menu"
    m-domain
    exit 1
fi

echo -e "[ ${green}INFO${NC} ] Starting renew cert (force)... " 
sleep 1
"$ACME" --set-default-ca --server letsencrypt >/dev/null 2>&1
if ! "$ACME" --issue --force -d "$domain" --standalone -k ec-256; then
    echo -e "[ ${red}ERROR${NC} ] Gagal menerbitkan sertifikat untuk $domain."
    systemctl start nginx 2>/dev/null
    read -n 1 -s -r -p "Press any key to back on menu"
    m-domain
    exit 1
fi
if ! "$ACME" --installcert -d "$domain" \
        --fullchainpath /etc/xray/xray.crt \
        --keypath /etc/xray/xray.key --ecc; then
    echo -e "[ ${red}ERROR${NC} ] Gagal memasang sertifikat ke /etc/xray."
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
