#!/bin/bash

#String/Request Data
#Getting
# MYIP tidak dipakai di script ini; dulu tetap memanggil jaringan
# (wget -qO- ...) yang menambah latensi/timeout. Ambil dari cache lokal saja.
MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
#MYIP=$(wget -qO- https://ipv4.icanhazip.com);
#MYIP=$(wget -qO- https://ipv6.icanhazip.com);
clear
apt install jq curl -y
sub=$(</dev/urandom tr -dc a-z | head -c4)
DOMAIN="${CF_DOMAIN:-tokomard.store}"
SUB_DOMAIN=${sub}${DOMAIN}
# Kredensial Cloudflare dibaca dari environment / file lokal, tidak di-commit.
#   export CF_ID="email@domain" CF_KEY="<global-api-key>"
if [ -z "${CF_ID:-}" ] && [ -r /etc/xray/.cf_id ]; then
    CF_ID="$(tr -d '[:space:]' < /etc/xray/.cf_id)"
fi
if [ -z "${CF_KEY:-}" ] && [ -r /etc/xray/.cf_key ]; then
    CF_KEY="$(tr -d '[:space:]' < /etc/xray/.cf_key)"
fi
if [ -z "${CF_ID:-}" ] || [ -z "${CF_KEY:-}" ]; then
    echo "ERROR: CF_ID / CF_KEY belum diset. Set environment atau /etc/xray/.cf_id + /etc/xray/.cf_key (chmod 600)." >&2
    exit 1
fi
set -euo pipefail
IP=$(curl -sS ifconfig.me);
echo "Updating DNS for ${SUB_DOMAIN}..."
ZONE=$(curl -sLX GET "https://api.cloudflare.com/client/v4/zones?name=${DOMAIN}&status=active" \
     -H "X-Auth-Email: ${CF_ID}" \
     -H "X-Auth-Key: ${CF_KEY}" \
     -H "Content-Type: application/json" | jq -r .result[0].id)

RECORD=$(curl -sLX GET "https://api.cloudflare.com/client/v4/zones/${ZONE}/dns_records?name=${SUB_DOMAIN}" \
     -H "X-Auth-Email: ${CF_ID}" \
     -H "X-Auth-Key: ${CF_KEY}" \
     -H "Content-Type: application/json" | jq -r .result[0].id)

if [[ "${#RECORD}" -le 10 ]]; then
     RECORD=$(curl -sLX POST "https://api.cloudflare.com/client/v4/zones/${ZONE}/dns_records" \
     -H "X-Auth-Email: ${CF_ID}" \
     -H "X-Auth-Key: ${CF_KEY}" \
     -H "Content-Type: application/json" \
     --data '{"type":"A","name":"'${SUB_DOMAIN}'","content":"'${IP}'","ttl":120,"proxied":false}' | jq -r .result.id)
fi

RESULT=$(curl -sLX PUT "https://api.cloudflare.com/client/v4/zones/${ZONE}/dns_records/${RECORD}" \
     -H "X-Auth-Email: ${CF_ID}" \
     -H "X-Auth-Key: ${CF_KEY}" \
     -H "Content-Type: application/json" \
     --data '{"type":"A","name":"'${SUB_DOMAIN}'","content":"'${IP}'","ttl":120,"proxied":false}')
     
echo "Host : $SUB_DOMAIN"
echo $SUB_DOMAIN > /root/domain
echo "IP=$SUB_DOMAIN" > /var/lib/ipvps.conf
sleep 1
yellow() { echo -e "\\033[33;1m${*}\\033[0m"; }
yellow "Domain added.."
sleep 3
domain=$(cat /root/domain)
cp -r /root/domain /etc/xray/domain
