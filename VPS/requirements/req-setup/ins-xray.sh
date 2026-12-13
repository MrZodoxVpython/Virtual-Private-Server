#!/bin/bash
#BenjaminWickman
#MrZodoxVpython
#Tokomard
# BUG LAMA: `rm -rf /root/ins-xray.sh` dijalankan di awal, sehingga bila
# instalasi gagal di tengah script tidak bisa dijalankan ulang. Penghapusan
# dipindah ke akhir script.
clear
# --- Colored Output Functions ---
green()    { echo -e "\033[32;1m${*}\033[0m"; }
red()      { echo -e "\033[31;1m${*}\033[0m"; }

# --- fetch_file: unduh + verifikasi (fail-closed) ---
# Dulu `wget -O <bin> <url> && chmod +x`: 404 -> file HTML berisi
# "404: Not Found" terpasang sebagai /usr/bin/add-ws dan di-chmod +x.
fetch_file() {
    local url="$1" dest="$2" tmp rc=0
    tmp="$(mktemp)" || return 1
    if ! curl -fsSL --connect-timeout 10 --max-time 120 -o "$tmp" "$url"; then
        red "Gagal unduh: $url"; rm -f "$tmp"; return 1
    fi
    if [ ! -s "$tmp" ]; then
        red "File kosong: $url"; rm -f "$tmp"; return 1
    fi
    if head -c 200 "$tmp" | grep -qiE '<!doctype|<html|404: not found'; then
        red "Respons HTML/404: $url"; rm -f "$tmp"; return 1
    fi
    mkdir -p "$(dirname "$dest")" || { rm -f "$tmp"; return 1; }
    install -m 755 "$tmp" "$dest" || rc=1
    rm -f "$tmp"
    return $rc
}

yellow()   { echo -e "\033[33;1m${*}\033[0m"; }
tyblue()   { echo -e "\033[36;1m${*}\033[0m"; }
purple()   { echo -e "\033[35;1m${*}\033[0m"; }

# MYIP tidak dipakai di script ini; dulu tetap memanggil jaringan
# (wget -qO- ...) yang menambah latensi/timeout. Ambil dari cache lokal saja.
MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
green "Checking VPS"
clear
yellow "Checking the systems ...."
date
green "done step 1 ....."
domain=$(cat /etc/xray/domain)
sleep 0.5
mkdir -p /etc/xray 

# ... bagian instalasi dan setting sistem sama seperti aslinya ...

# --- Wildcard SSL Certificate Installation via acme.sh with Cloudflare DNS API ---

green "[ BENJAMIN ] Installing acme.sh for wildcard certificate issuance"

systemctl stop nginx
red "[ BENJAMIN ] If you getting error than run 'systemctl start nginx' right!"
sleep 2

# === KONFIGURASI ===
DOMAIN=$(cat /etc/xray/domain)
CERT_DIR="/etc/xray"
ACME_DIR="$HOME/.acme.sh"

# === 1. TOKEN CLOUDFLARE (JANGAN HARDCODE) ===
# Token dibaca dari environment atau file lokal yang tidak di-commit.
# Set sebelum menjalankan installer:
#   export CF_Token="<token-baru>"
# atau simpan di /etc/xray/.cf_token (chmod 600).
if [ -z "${CF_Token:-}" ] && [ -r /etc/xray/.cf_token ]; then
    CF_Token="$(tr -d '[:space:]' < /etc/xray/.cf_token)"
fi
if [ -z "${CF_Token:-}" ]; then
    red "[ BENJAMIN ] CF_Token kosong — sertifikat wildcard dilewati."
    red "             Set CF_Token atau isi /etc/xray/.cf_token (chmod 600)."
else
    export CF_Token
fi

# === 2. INSTALASI acme.sh ===
echo -e "\e[1;32m[ BENJAMIN ] Installing acme.sh for wildcard certificate issuance\e[0m"
# Jangan `curl | sh` (RCE tanpa verifikasi). Unduh ke file, cek sintaks, baru jalankan.
_acme_installer="$(mktemp)"
if curl -fsSL --connect-timeout 10 --max-time 120 -o "$_acme_installer" https://get.acme.sh \
   && [ -s "$_acme_installer" ] \
   && bash -n "$_acme_installer" 2>/dev/null; then
    sh "$_acme_installer"
else
    red "[ BENJAMIN ] Gagal mengunduh/verifikasi installer acme.sh — dilewati."
    rm -f "$_acme_installer"
fi
rm -f "$_acme_installer"

# BUG LAMA: `source ~/.bashrc` di tengah script bisa error / memicu efek
# samping interaktif (alias, prompt, exit). Tidak diperlukan di sini.

# === 3. DAPATKAN SERTIFIKAT ===
# Email akun ACME bisa diatur lewat ACME_EMAIL; default tetap kompatibel.
ACME_EMAIL="${ACME_EMAIL:-mrzodoxvpython@email.com}"
$ACME_DIR/acme.sh --register-account -m "$ACME_EMAIL"
$ACME_DIR/acme.sh --issue --dns dns_cf -d "*.${DOMAIN}" -d "${DOMAIN}" --force
if [ $? -ne 0 ]; then
    echo -e "\e[1;31m[ ERROR ] Failed to issue certificate\e[0m"
    exit 1
fi

# === 4. INSTALL SERTIFIKAT KE DIREKTORI YANG DIGUNAKAN OLEH XRAY ===
mkdir -p ${CERT_DIR}
$ACME_DIR/acme.sh --install-cert -d "*.${DOMAIN}" \
  --key-file ${CERT_DIR}/xray.key \
  --fullchain-file ${CERT_DIR}/xray.crt \
  --reloadcmd "systemctl restart nginx"

# BUG LAMA: private key tidak pernah diproteksi. /etc/xray dibuat dengan mode
# default (755) sehingga xray.key world-readable. Kunci privat = identitas TLS.
# Hati-hati: xray.service berjalan sebagai User=www-data, jadi key TIDAK boleh
# 600 root:root (Xray tak bisa membacanya). Pakai 640 root:www-data.
if getent group www-data >/dev/null 2>&1; then
    chown root:www-data "${CERT_DIR}"/xray.key "${CERT_DIR}"/xray.crt 2>/dev/null || true
    chmod 640 "${CERT_DIR}"/xray.key 2>/dev/null || true
    # Direktori WAJIB bisa ditembus www-data (mode 750 saja dengan grup root
    # tetap memblokir Xray). Samakan dengan update.sh dan client/backup.sh.
    chgrp www-data "${CERT_DIR}" 2>/dev/null || true
else
    chmod 600 "${CERT_DIR}"/xray.key 2>/dev/null || true
fi
chmod 644 "${CERT_DIR}"/xray.crt 2>/dev/null || true
chmod 750 "${CERT_DIR}" 2>/dev/null || true

# === 5. CEK DAN RESTART NGINX ===
echo -e "\e[1;34m[ INFO ] Restarting Nginx...\e[0m"
systemctl restart nginx
if [ $? -ne 0 ]; then
    echo -e "\e[1;31m[ ERROR ] Nginx failed to restart. Showing status:\e[0m"
    systemctl status nginx --no-pager
    exit 2
fi

echo -e "\e[1;32m[ SUCCESS ] Wildcard certificate installed and Nginx restarted successfully.\e[0m"


#mkdir -p /root/.acme.sh
#curl https://get.acme.sh | sh
#export PATH="/root/.acme.sh:$PATH"

# *** SET VARIABEL CLOUDFLARE API TOKEN DISINI ***
#CF_Token="<token-baru>"
#export CF_Token

# issue wildcard certificate menggunakan DNS API Cloudflare
#/root/.acme.sh/acme.sh --issue --dns dns_cf -d "*.$domain" -d "$domain"

#if [ $? -ne 0 ]; then
#  red "Failed to issue wildcard certificate for $domain"
#  exit 1
#fi

#/root/.acme.sh/acme.sh --installcert -d "*.$domain" -d "$domain" \
#--key-file /etc/xray/xray.key \
#--fullchain-file /etc/xray/xray.crt \
#--ecc

#green "[ BENJAMIN ] Wildcard certificate installed at /etc/xray/xray.crt and /etc/xray/xray.key"

# Setup cron renew for acme.sh wildcard cert
echo -n '#!/bin/bash
systemctl stop nginx
/root/.acme.sh/acme.sh --cron --home "/root/.acme.sh" &> /root/renew_ssl.log
systemctl start nginx
systemctl status nginx --no-pager --lines=0
' > /usr/local/bin/ssl_renew.sh
chmod +x /usr/local/bin/ssl_renew.sh

if ! crontab -l | grep -q 'ssl_renew.sh'; then
  (crontab -l 2>/dev/null; echo "15 3 */3 * * /usr/local/bin/ssl_renew.sh") | crontab -
fi

mkdir -p /home/vps/public_html

green "=== SETTING UUID AND JSON CONF ==="
# set uuid
uuid=$(cat /proc/sys/kernel/random/uuid)
# xray config
cat > /etc/xray/config.json << END
{
  "log" : {
    "access": "/var/log/xray/access.log",
    "error": "/var/log/xray/error.log",
    "loglevel": "info"
  },
  "inbounds": [
      {
      "listen": "127.0.0.1",
      "port": 10085,
      "protocol": "dokodemo-door",
      "settings": {
        "address": "127.0.0.1"
      },
      "tag": "api"
    },
   {
     "listen": "127.0.0.1",
     "port": "14016",
     "protocol": "vless",
      "settings": {
          "decryption":"none",
            "clients": [
               {
                 "id": "19bd1c2b-42d4-43ce-a4f7-31d50cb70264"                 
#vless
#& piles 3333-01-01
},{"id": "piles","email": "piles"
             }
          ]
       },
       "streamSettings":{
         "network": "ws",
            "wsSettings": {
                "path": "/vless"
          }
        }
     },
     {
     "listen": "127.0.0.1",
     "port": "23456",
     "protocol": "vmess",
      "settings": {
            "clients": [
               {
                 "id": "19bd1c2b-42d4-43ce-a4f7-31d50cb70264",
                 "alterId": 0
#vmess
### pimes 2222-01-01
},{"id": "pimes","alterId": 0,"email": "pimes"
             }
          ]
       },
       "streamSettings":{
         "network": "ws",
            "wsSettings": {
                "path": "/vmess"
          }
        }
     },
    {
      "listen": "127.0.0.1",
      "port": "25432",
      "protocol": "trojan",
      "settings": {
          "decryption":"none",
           "clients": [
              {
                 "password": "19bd1c2b-42d4-43ce-a4f7-31d50cb70264"
#trojanws
#! benjaminwickman 2222-01-01
},{"password": "benjaminwickman","email": "benjaminwickman"
              }
          ],
         "udp": true
       },
       "streamSettings":{
           "network": "ws",
           "wsSettings": {
               "path": "/trojan-ws"
            }
         }
     },
    {
         "listen": "127.0.0.1",
        "port": "30300",
        "protocol": "shadowsocks",
        "settings": {
           "clients": [
           {
           "method": "aes-128-gcm",
          "password": "19bd1c2b-42d4-43ce-a4f7-31d50cb70264"
#ssws
#$ sadowsok 2066-07-04
},{"password": "6b3b1e6d-d904-416e-89f4-febfb9e0d0fc","method": "aes-128-gcm","email": "sadowsok"
           }
          ],
          "network": "tcp,udp"
       },
       "streamSettings":{
          "network": "ws",
             "wsSettings": {
               "path": "/ss-ws"
           }
        }
     },
      {
        "listen": "127.0.0.1",
     "port": "24456",
        "protocol": "vless",
        "settings": {
         "decryption":"none",
           "clients": [
             {
               "id": "19bd1c2b-42d4-43ce-a4f7-31d50cb70264"
#vlessgrpc
#& piles 3333-01-01
},{"id": "piles","email": "piles"
             }
          ]
       },
          "streamSettings":{
             "network": "grpc",
             "grpcSettings": {
                "serviceName": "vless-grpc"
           }
        }
     },
     {
      "listen": "127.0.0.1",
     "port": "31234",
     "protocol": "vmess",
      "settings": {
            "clients": [
               {
                 "id": "19bd1c2b-42d4-43ce-a4f7-31d50cb70264",
                 "alterId": 0
#vmessgrpc
### pimes 2222-01-01
},{"id": "pimes","alterId": 0,"email": "pimes"
             }
          ]
       },
       "streamSettings":{
         "network": "grpc",
            "grpcSettings": {
                "serviceName": "vmess-grpc"
          }
        }
     },
     {
        "listen": "127.0.0.1",
     "port": "33456",
        "protocol": "trojan",
        "settings": {
          "decryption":"none",
             "clients": [
               {
                 "password": "19bd1c2b-42d4-43ce-a4f7-31d50cb70264"
#trojangrpc
#! benjaminwickman 2222-01-01
},{"password": "benjaminwickman","email": "benjaminwickman"
               }
           ]
        },
         "streamSettings":{
         "network": "grpc",
           "grpcSettings": {
               "serviceName": "trojan-grpc"
         }
      }
   },
   {
    "listen": "127.0.0.1",
    "port": "30310",
    "protocol": "shadowsocks",
    "settings": {
        "clients": [
          {
             "method": "aes-128-gcm",
             "password": "19bd1c2b-42d4-43ce-a4f7-31d50cb70264"
#ssgrpc
#$ sadowsok 2066-07-04
},{"password": "6b3b1e6d-d904-416e-89f4-febfb9e0d0fc","method": "aes-128-gcm","email": "sadowsok"
           }
         ],
           "network": "tcp,udp"
      },
    "streamSettings":{
     "network": "grpc",
        "grpcSettings": {
           "serviceName": "ss-grpc"
          }
       }
    }
  ],
  "outbounds": [
    {
      "protocol": "freedom",
      "settings": {}
    },
    {
      "protocol": "blackhole",
      "settings": {},
      "tag": "blocked"
    }
  ],
  "routing": {
    "rules": [
      {
        "type": "field",
        "ip": [
          "0.0.0.0/8",
          "10.0.0.0/8",
          "100.64.0.0/10",
          "169.254.0.0/16",
          "172.16.0.0/12",
          "192.0.0.0/24",
          "192.0.2.0/24",
          "192.168.0.0/16",
          "198.18.0.0/15",
          "198.51.100.0/24",
          "203.0.113.0/24",
          "::1/128",
          "fc00::/7",
          "fe80::/10"
        ],
        "outboundTag": "blocked"
      },
      {
        "inboundTag": [
          "api"
        ],
        "outboundTag": "api",
        "type": "field"
      },
      {
        "type": "field",
        "outboundTag": "blocked",
        "protocol": [
          "bittorrent"
        ]
      }
    ]
  },
  "stats": {},
  "api": {
    "services": [
      "StatsService"
    ],
    "tag": "api"
  },
  "policy": {
    "levels": {
      "0": {
        "statsUserDownlink": true,
        "statsUserUplink": true
      }
    },
    "system": {
      "statsInboundUplink": true,
      "statsInboundDownlink": true,
      "statsOutboundUplink" : true,
      "statsOutboundDownlink" : true
    }
  }
}
END

rm -rf /etc/systemd/system/xray.service.d
rm -rf /etc/systemd/system/xray@.service
cat <<EOF > /etc/systemd/system/xray.service
# BUG LAMA: header [Unit] hilang, sehingga systemd mengabaikan Description,
# Documentation, dan After= ("Assignment outside of section. Ignoring."),
# artinya urutan start terhadap network tidak dijamin.
[Unit]
Description=Xray Service
Documentation=https://github.com/xtls
After=network.target nss-lookup.target

[Service]
User=www-data
CapabilityBoundingSet=CAP_NET_ADMIN CAP_NET_BIND_SERVICE
AmbientCapabilities=CAP_NET_ADMIN CAP_NET_BIND_SERVICE
NoNewPrivileges=true
ExecStart=/usr/local/bin/xray run -config /etc/xray/config.json
Restart=on-failure
RestartPreventExitStatus=23
LimitNPROC=10000
LimitNOFILE=1000000

[Install]
WantedBy=multi-user.target
EOF

sudo mkdir -p /var/log/xray
sudo chown -R www-data:www-data /var/log/xray
sudo chmod 755 /var/log/xray

#sudo chown -R www-data:www-data /etc/xray
#sudo chmod -R 755 /etc/xray

sudo touch /var/log/xray/access.log
sudo chown www-data:www-data /var/log/xray/access.log
sudo chmod 644 /var/log/xray/access.log

sudo systemctl daemon-reload
sudo systemctl restart xray
sudo systemctl status xray --no-pager --lines=0

cat <<EOF > /etc/systemd/system/runn.service
[Unit]
Description=benjaminwickmandev
After=network.target

[Service]
Type=simple
ExecStartPre=-/usr/bin/mkdir -p /var/run/xray
ExecStart=/usr/bin/chown www-data:www-data /var/run/xray
Restart=on-abort

[Install]
WantedBy=multi-user.target
EOF

green "=== ALL HAS BEEN COMPLETED ==="

#nginx config
green "=== CONFIGURING THE NGINX CONF ==="
# Catatan: komentar tidak boleh disisipkan di dalam blok nginx di bawah —
# nginx tidak mengenal `#` di dalam direktif hasil heredoc ini, dan blok ini
# nanti diperluas dengan `sed -i '$ i...'`. Perubahan TLS (buang 3DES dan
# TLSv1.1) ada di baris ssl_ciphers/ssl_protocols.
cat <<EOF > /etc/nginx/conf.d/xray.conf
    server {
             listen 80;
             listen [::]:80;
             listen 443 ssl http2 reuseport;
             listen [::]:443 http2 reuseport;	
             server_name *.$domain;
             ssl_certificate /etc/xray/xray.crt;
             ssl_certificate_key /etc/xray/xray.key;
             ssl_ciphers EECDH+CHACHA20:EECDH+CHACHA20-draft:EECDH+ECDSA+AES128:EECDH+aRSA+AES128:RSA+AES128:EECDH+ECDSA+AES256:EECDH+aRSA+AES256:RSA+AES256:!MD5;
             ssl_protocols TLSv1.2 TLSv1.3;
             root /home/vps/public_html;
        }
EOF

sed -i '$ ilocation = /vless' /etc/nginx/conf.d/xray.conf
sed -i '$ i{' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_redirect off;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_pass http://127.0.0.1:14016;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_http_version 1.1;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header X-Real-IP \$remote_addr;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header Upgrade \$http_upgrade;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header Connection "upgrade";' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header Host \$http_host;' /etc/nginx/conf.d/xray.conf
sed -i '$ i}' /etc/nginx/conf.d/xray.conf

sed -i '$ ilocation = /vmess' /etc/nginx/conf.d/xray.conf
sed -i '$ i{' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_redirect off;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_pass http://127.0.0.1:23456;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_http_version 1.1;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header X-Real-IP \$remote_addr;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header Upgrade \$http_upgrade;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header Connection "upgrade";' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header Host \$http_host;' /etc/nginx/conf.d/xray.conf
sed -i '$ i}' /etc/nginx/conf.d/xray.conf

sed -i '$ ilocation = /trojan-ws' /etc/nginx/conf.d/xray.conf
sed -i '$ i{' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_redirect off;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_pass http://127.0.0.1:25432;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_http_version 1.1;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header X-Real-IP \$remote_addr;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header Upgrade \$http_upgrade;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header Connection "upgrade";' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header Host \$http_host;' /etc/nginx/conf.d/xray.conf
sed -i '$ i}' /etc/nginx/conf.d/xray.conf

sed -i '$ ilocation = /ss-ws' /etc/nginx/conf.d/xray.conf
sed -i '$ i{' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_redirect off;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_pass http://127.0.0.1:30300;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_http_version 1.1;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header X-Real-IP \$remote_addr;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header Upgrade \$http_upgrade;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header Connection "upgrade";' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header Host \$http_host;' /etc/nginx/conf.d/xray.conf
sed -i '$ i}' /etc/nginx/conf.d/xray.conf

sed -i '$ ilocation /' /etc/nginx/conf.d/xray.conf
sed -i '$ i{' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_redirect off;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_pass http://127.0.0.1:700;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_http_version 1.1;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header X-Real-IP \$remote_addr;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header Upgrade \$http_upgrade;' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header Connection "upgrade";' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_set_header Host \$http_host;' /etc/nginx/conf.d/xray.conf
sed -i '$ i}' /etc/nginx/conf.d/xray.conf

sed -i '$ ilocation ^~ /vless-grpc' /etc/nginx/conf.d/xray.conf
sed -i '$ i{' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_redirect off;' /etc/nginx/conf.d/xray.conf
sed -i '$ igrpc_set_header X-Real-IP \$remote_addr;' /etc/nginx/conf.d/xray.conf
sed -i '$ igrpc_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;' /etc/nginx/conf.d/xray.conf
sed -i '$ igrpc_set_header Host \$http_host;' /etc/nginx/conf.d/xray.conf
sed -i '$ igrpc_pass grpc://127.0.0.1:24456;' /etc/nginx/conf.d/xray.conf
sed -i '$ i}' /etc/nginx/conf.d/xray.conf

sed -i '$ ilocation ^~ /vmess-grpc' /etc/nginx/conf.d/xray.conf
sed -i '$ i{' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_redirect off;' /etc/nginx/conf.d/xray.conf
sed -i '$ igrpc_set_header X-Real-IP \$remote_addr;' /etc/nginx/conf.d/xray.conf
sed -i '$ igrpc_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;' /etc/nginx/conf.d/xray.conf
sed -i '$ igrpc_set_header Host \$http_host;' /etc/nginx/conf.d/xray.conf
sed -i '$ igrpc_pass grpc://127.0.0.1:31234;' /etc/nginx/conf.d/xray.conf
sed -i '$ i}' /etc/nginx/conf.d/xray.conf

sed -i '$ ilocation ^~ /trojan-grpc' /etc/nginx/conf.d/xray.conf
sed -i '$ i{' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_redirect off;' /etc/nginx/conf.d/xray.conf
sed -i '$ igrpc_set_header X-Real-IP \$remote_addr;' /etc/nginx/conf.d/xray.conf
sed -i '$ igrpc_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;' /etc/nginx/conf.d/xray.conf
sed -i '$ igrpc_set_header Host \$http_host;' /etc/nginx/conf.d/xray.conf
sed -i '$ igrpc_pass grpc://127.0.0.1:33456;' /etc/nginx/conf.d/xray.conf
sed -i '$ i}' /etc/nginx/conf.d/xray.conf

sed -i '$ ilocation ^~ /ss-grpc' /etc/nginx/conf.d/xray.conf
sed -i '$ i{' /etc/nginx/conf.d/xray.conf
sed -i '$ iproxy_redirect off;' /etc/nginx/conf.d/xray.conf
sed -i '$ igrpc_set_header X-Real-IP \$remote_addr;' /etc/nginx/conf.d/xray.conf
sed -i '$ igrpc_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;' /etc/nginx/conf.d/xray.conf
sed -i '$ igrpc_set_header Host \$http_host;' /etc/nginx/conf.d/xray.conf
sed -i '$ igrpc_pass grpc://127.0.0.1:30310;' /etc/nginx/conf.d/xray.conf
sed -i '$ i}' /etc/nginx/conf.d/xray.conf

green "[ BENJAMIN-SERVICE ] Restart All service"
systemctl daemon-reload
sleep 0.5
green "[ BENJAMIN ] Enable & restart xray "
systemctl daemon-reload
systemctl enable xray
systemctl restart xray
# BUG LAMA: nginx di-restart tanpa validasi. Kalau xray.conf invalid (mis. $domain
# kosong -> server_name *.), nginx mati total. Validasi dulu, rollback bila gagal.
if nginx -t >/dev/null 2>&1; then
    systemctl restart nginx
else
    red "[ BENJAMIN ] nginx -t GAGAL — xray.conf dihapus, nginx lama dipertahankan."
    nginx -t || true
    rm -f /etc/nginx/conf.d/xray.conf
    systemctl restart nginx || true
fi
systemctl enable runn
systemctl restart runn
green "=== ALL HAS BEEN COMPLETED ==="

cd

yellow "[ BENJAMIN ] === PROCESSING INSTALL ACCOUNT CONTROLS ==="
# Helper lock config (flock). Dipakai add-*/del-*/renew-*/trial*/acc-control/
# auto-locked agar tidak bentrok dengan cron auto-lock. Harus terpasang SEBELUM
# skrip-skrip itu diunduh, kalau tidak xray_lock = command-not-found.
mkdir -p /usr/local/lib/vps-update
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/lib/xray-lock.sh" /usr/local/lib/vps-update/xray-lock.sh \
    || red "WARN: xray-lock helper gagal diunduh (lock config dinonaktifkan)"
if fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/client/acc-control.sh" /etc/xray/auto-lock.sh; then
    # Pasang cron auto-lock harian + unduh worker /etc/xray/auto-locked.sh.
    # Tanpa langkah ini, cron TIDAK PERNAH ada (dulu --install tak pernah dipanggil).
    /etc/xray/auto-lock.sh --install || red "WARN: auto-lock --install gagal (cron tidak terpasang)"
else
    red "WARN: acc-control gagal diunduh — auto-lock tidak tersedia"
fi

# autocommit-service: hanya disalin, TIDAK dijalankan otomatis.
# Aktifkan secara sadar lewat /etc/xray/autocommit.conf (lihat header script).
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/etc/autocommit-service.sh" /etc/xray/autocommit-service.sh || red "WARN: autocommit-service gagal diunduh"
green "=== ACCOUNT CONTROLS INSTALLED (autocommit NONAKTIF) ==="

cd /usr/bin/

# vmess
yellow "[ BENJAMIN ]" green "=== PROCESSING INSTALL THE VMESS SERVICE ==="
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xray/vmess/add-ws.sh" /usr/bin/add-ws || red "WARN: add-ws gagal diunduh"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xray/vmess/trialvmess.sh" /usr/bin/trialvmess || red "WARN: trialvmess gagal diunduh"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xray/vmess/renew-ws.sh" /usr/bin/renew-ws || red "WARN: renew-ws gagal diunduh"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xray/vmess/del-ws.sh" /usr/bin/del-ws || red "WARN: del-ws gagal diunduh"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xray/vmess/cek-ws.sh" /usr/bin/cek-ws || red "WARN: cek-ws gagal diunduh"
echo "=== ALL DONE ==="

# vless
yellow "[ BENJAMIN ]" green "=== PROCESSING INSTALL VLESS SERVICE ==="
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xray/vless/add-vless.sh" /usr/bin/add-vless || red "WARN: add-vless gagal diunduh"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xray/vless/trialvless.sh" /usr/bin/trialvless || red "WARN: trialvless gagal diunduh"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xray/vless/renew-vless.sh" /usr/bin/renew-vless || red "WARN: renew-vless gagal diunduh"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xray/vless/del-vless.sh" /usr/bin/del-vless || red "WARN: del-vless gagal diunduh"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xray/vless/cek-vless.sh" /usr/bin/cek-vless || red "WARN: cek-vless gagal diunduh"
green "=== ALL DONE ==="

# trojan
yellow "[ BENJAMIN ]" green "=== PROCESSING INSTALL TROJAN SERVICE ==="
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xray/trojan/add-tr.sh" /usr/bin/add-tr || red "WARN: add-tr gagal diunduh"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xray/trojan/trialtrojan.sh" /usr/bin/trialtrojan || red "WARN: trialtrojan gagal diunduh"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xray/trojan/del-tr.sh" /usr/bin/del-tr || red "WARN: del-tr gagal diunduh"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xray/trojan/renew-tr.sh" /usr/bin/renew-tr || red "WARN: renew-tr gagal diunduh"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xray/trojan/cek-tr.sh" /usr/bin/cek-tr || red "WARN: cek-tr gagal diunduh"
green "=== ALL DONE ==="

# shadowsocks
yellow "[ BENJAMIN ]" green "=== PROCESSING INSTALL SHADOWSHOCKS SERVICE ==="
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xray/shadowshocks/add-ssws.sh" /usr/bin/add-ssws || red "WARN: add-ssws gagal diunduh"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xray/shadowshocks/trialssws.sh" /usr/bin/trialssws || red "WARN: trialssws gagal diunduh"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xray/shadowshocks/del-ssws.sh" /usr/bin/del-ssws || red "WARN: del-ssws gagal diunduh"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xray/shadowshocks/renew-ssws.sh" /usr/bin/renew-ssws || red "WARN: renew-ssws gagal diunduh"
green "=== ALL DONE ==="

yellow "[ BENJAMIN ]" green " === PROCESS FINISHING ALL INSTALATION ==="
sleep 0.5
yellow() { echo -e "\\033[33;1m${*}\\033[0m"; }
yellow "xray/Vmess"
yellow "xray/Vless"

mv /root/domain /etc/xray/ 
if [ -f /root/scdomain ];then
rm /root/scdomain > /dev/null 2>&1
fi
cd
touch /var/log/xray-clean.log
chmod 644 /var/log/xray-clean.log
chown root:root /var/log/xray-clean.log
chmod 755 /usr/bin/backup
apt install rclone -y

yellow "[ BENJAMIN ]" tyblue "=== ALL HAS BEEN COMPLETE! ==="
clear
rm -rf ins-xray.sh
