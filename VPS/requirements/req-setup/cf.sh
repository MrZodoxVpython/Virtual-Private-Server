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
# BUG LAMA: tanpa timeout, `curl` bisa menggantung lama kalau ifconfig.me
# lambat/diblokir, dan `set -euo pipefail` membuat script mati tanpa pesan.
IP=$(curl -sS --max-time 10 https://ifconfig.me 2>/dev/null || true)
if [ -z "$IP" ]; then
    IP=$(curl -sS --max-time 10 https://api.ipify.org 2>/dev/null || true)
fi
if [ -z "$IP" ]; then
    echo "ERROR: gagal mendapatkan IP publik VPS." >&2
    exit 1
fi
echo "Updating DNS for ${SUB_DOMAIN}..."
ZONE=$(curl -sLX GET --max-time 20 --connect-timeout 10 "https://api.cloudflare.com/client/v4/zones?name=${DOMAIN}&status=active" \
     -H "X-Auth-Email: ${CF_ID}" \
     -H "X-Auth-Key: ${CF_KEY}" \
     -H "Content-Type: application/json" | jq -r '.result[0].id // empty')

# Jangan lanjut dengan zone kosong/"null": URL jadi /zones/null/... dan
# semua langkah berikutnya gagal dengan pesan membingungkan.
if [[ -z "$ZONE" || "$ZONE" == "null" ]]; then
     echo "ERROR: zone Cloudflare untuk ${DOMAIN} tidak ditemukan." >&2
     echo "       Periksa CF_ID/CF_KEY dan pastikan domain ada di akun itu." >&2
     exit 1
fi

RECORD=$(curl -sLX GET --max-time 20 --connect-timeout 10 "https://api.cloudflare.com/client/v4/zones/${ZONE}/dns_records?name=${SUB_DOMAIN}" \
     -H "X-Auth-Email: ${CF_ID}" \
     -H "X-Auth-Key: ${CF_KEY}" \
     -H "Content-Type: application/json" | jq -r '.result[0].id // empty')

# Body JSON dirakit dengan jq -n --arg, bukan penggabungan string: nilai
# seperti tanda kutip di CF_DOMAIN tidak bisa merusak/menyuntik JSON.
PAYLOAD=$(jq -nc --arg name "$SUB_DOMAIN" --arg ip "$IP" \
     '{type:"A",name:$name,content:$ip,ttl:120,proxied:false}')

# Cloudflare mengembalikan null (bukan string kosong) jika record tidak ada.
# Cek eksplisit, jangan pakai heuristik panjang string.
if [[ -z "$RECORD" || "$RECORD" == "null" ]]; then
     RECORD=$(curl -sLX POST --max-time 20 --connect-timeout 10 "https://api.cloudflare.com/client/v4/zones/${ZONE}/dns_records" \
     -H "X-Auth-Email: ${CF_ID}" \
     -H "X-Auth-Key: ${CF_KEY}" \
     -H "Content-Type: application/json" \
     --data "$PAYLOAD" | jq -r '.result.id // empty')
fi

if [[ -z "$RECORD" || "$RECORD" == "null" ]]; then
     echo "ERROR: gagal membuat record DNS untuk ${SUB_DOMAIN}." >&2
     exit 1
fi

RESULT=$(curl -sLX PUT --max-time 20 --connect-timeout 10 "https://api.cloudflare.com/client/v4/zones/${ZONE}/dns_records/${RECORD}" \
     -H "X-Auth-Email: ${CF_ID}" \
     -H "X-Auth-Key: ${CF_KEY}" \
     -H "Content-Type: application/json" \
     --data "$PAYLOAD")
     
# BUG LAMA: $RESULT tidak pernah diperiksa. Kalau update DNS gagal (token
# salah, record terkunci, rate limit), script TETAP menulis /root/domain dan
# /etc/xray/domain, lalu mencetak "Domain added..". Akibatnya VPS memakai
# domain yang DNS-nya tidak mengarah ke sana -> semua koneksi TLS gagal dan
# certbot juga gagal, tanpa petunjuk apa pun.
if ! printf '%s' "$RESULT" | jq -e '.success == true' >/dev/null 2>&1; then
    echo "ERROR: Cloudflare menolak pembaruan DNS." >&2
    printf '%s' "$RESULT" | jq -r '.errors[]? | "  - \(.code): \(.message)"' 2>/dev/null >&2
    echo "Domain TIDAK ditulis. Periksa CF_ID/CF_KEY dan record ${SUB_DOMAIN}." >&2
    exit 1
fi

echo "Host : $SUB_DOMAIN"
echo "$SUB_DOMAIN" > /root/domain
# JANGAN menulis "IP=<domain>" ke /var/lib/ipvps.conf: file itu dibaca
# sebagai sumber alamat IP (menu.sh, usernew.sh, cf.sh sendiri). Dulu baris
# ini menimpa IP dengan domain, sehingga output akun menampilkan domain
# di kolom "IP :" dan deteksi IP berikutnya ikut salah.
printf 'IP=%s\nDOMAIN=%s\n' "$IP" "$SUB_DOMAIN" > /var/lib/ipvps.conf
sleep 1
yellow() { echo -e "\\033[33;1m${*}\\033[0m"; }
yellow "Domain added.."
sleep 3
domain=$(cat /root/domain)
cp -r /root/domain /etc/xray/domain
