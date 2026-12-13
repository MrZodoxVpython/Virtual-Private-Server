#!/bin/bash

# MYIP tidak dipakai di script ini; dulu tetap memanggil jaringan
# (wget -qO- ...) yang menambah latensi/timeout. Ambil dari cache lokal saja.
MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
echo "Checking VPS"
clear

cekray=$(grep -ow "XRAY" /root/log-install.txt | sort | uniq)
if [ "$cekray" = "XRAY" ]; then
    domainlama=$(cat /etc/xray/domain)
else
    domainlama=$(cat /etc/v2ray/domain)
fi

clear
echo -e "[ ${green}INFO${NC} ] Start " 
sleep 0.5
systemctl stop nginx

domain=$(cat /var/lib/ipvps.conf | cut -d'=' -f2)
Cek=$(lsof -i:80 | awk 'NR==2 {print $1}')

if [[ ! -z "$Cek" ]]; then
    sleep 1
    echo -e "[ ${red}WARNING${NC} ] Detected port 80 used by $Cek " 
    systemctl stop $Cek
    sleep 2
    echo -e "[ ${green}INFO${NC} ] Processing to stop $Cek " 
    sleep 1
fi

echo -e "[ ${green}INFO${NC} ] Starting renew cert... " 
sleep 2
/root/.acme.sh/acme.sh --set-default-ca --server letsencrypt
/root/.acme.sh/acme.sh --issue --force -d $domain --standalone -k ec-256
~/.acme.sh/acme.sh --installcert -d $domain --fullchainpath /etc/xray/xray.crt --keypath /etc/xray/xray.key --ecc
echo -e "[ ${green}INFO${NC} ] Renew cert done... " 
sleep 2

if [[ ! -z "$Cek" ]]; then
    echo -e "[ ${green}INFO${NC} ] Starting service $Cek " 
    systemctl restart $Cek
fi

systemctl restart nginx

echo $domain > /etc/xray/domain
echo $domain > /etc/v2ray/domain

echo -e "[ ${green}INFO${NC} ] All finished... " 
sleep 0.5
echo ""
read -n 1 -s -r -p "Press any key to back on menu"
m-domain
