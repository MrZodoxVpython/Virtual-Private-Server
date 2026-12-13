#!/bin/bash
#Benjamin-Dev
#==========================================
#Color
RED='\033[0;31m'
NC='\033[0m'
GREEN='\033[0;32m'
ORANGE='\033[0;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
CYAN='\033[0;36m'
LIGHT='\033[0;37m'
#==========================================
#Tokomard

# IP publik dengan fallback berlapis. Dulu `MYIP=$(wget -qO- ...)`:
# kalau jaringan/DNS gagal, MYIP kosong dan link config tercetak
# sebagai "http://:81/..." (host hilang).
_get_myip() {
    local ip
    for src in https://ipv4.icanhazip.com https://ifconfig.co https://api.ipify.org; do
        ip="$(curl -fsSL --connect-timeout 8 --max-time 15 "$src" 2>/dev/null | tr -d '[:space:]')"
        if printf '%s' "$ip" | grep -qE '^[0-9]{1,3}(\.[0-9]{1,3}){3}$'; then
            printf '%s' "$ip"; return 0
        fi
    done
    ip="$(hostname -I 2>/dev/null | awk '{print $1}')"
    printf '%s' "$ip"
}
MYIP="$(_get_myip)"
echo "Checking VPS"
# Fail-closed: IP harus terdaftar di daftar lisensi (ipmini), bukan
# membandingkan variabel dengan dirinya sendiri (yang selalu true).
_licensed() {
    local f
    for f in /etc/xray/ipmini /etc/xray/ipmini.local; do
        [ -s "$f" ] || continue
        awk -v ip="$MYIP" '$1 == "###" && $2 == ip { found = 1 } END { exit !found }' "$f" && return 0
    done
    return 1
}
if [ -n "$MYIP" ] && _licensed; then
echo -e "${NC}${GREEN}Permission Accepted...${NC}"
else
echo -e "${NC}${RED}Permission Denied!${NC}";
exit 0
fi

clear
source /var/lib/ipvps.conf
if [[ "$IP" = "" ]]; then
domain=$(cat /etc/xray/domain)
else
domain=$IP
fi

tls="443"
ntls="80"
until [[ $user =~ ^[a-zA-Z0-9_]+$ && ${CLIENT_EXISTS} == '0' ]]; do
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\\E[0;41;36m      Add Shadowsocks Account    \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"

                read -rp "User: " -e user
                CLIENT_EXISTS=$(grep -w -- "$user" /etc/xray/config.json | wc -l)

                if [[ ${CLIENT_EXISTS} -gt 0 ]]; then
clear
            echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
            echo -e "\\E[0;41;36m      Add Shadowsocks Account      \E[0m"
            echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
                        echo ""
                        echo "A client with the specified name was already created, please choose another name."
                        echo ""
                        echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
                        read -n 1 -s -r -p "Press any key to back on menu"
m-ssws
exit 1
                fi
        done

cipher="aes-128-gcm"
uuid=$(cat /proc/sys/kernel/random/uuid)
read -p "Expired (days): " masaaktif
# Validasi: $masaaktif masuk ke `date -d`. Tanpa cek, input kosong/huruf
# menghasilkan `exp` kosong dan sed menulis akun tanpa tanggal expired.
if ! [[ "$masaaktif" =~ ^[0-9]+$ ]] || [ "$masaaktif" -lt 1 ]; then
  echo "Expired harus angka hari >= 1."; exit 1
fi
exp=`date -d "$masaaktif days" +"%Y-%m-%d"` || { echo "Tanggal tidak valid"; exit 1; }
# Helper lock mungkin belum terpasang (instalasi lama, atau
# ins-xray.sh versi lama). Tanpa fallback ini `xray_lock` menjadi
# command-not-found dan `|| exit 1` mematikan menu add/del akun.
if [ -r /usr/local/lib/vps-update/xray-lock.sh ]; then
    . /usr/local/lib/vps-update/xray-lock.sh
fi
command -v xray_lock >/dev/null 2>&1 || xray_lock() { return 0; }
command -v xray_unlock >/dev/null 2>&1 || xray_unlock() { return 0; }
xray_lock 30 || exit 1
# Backup: kalau penyisipan gagal, config asli bisa dipulihkan.
BACKUP_LAST="/etc/xray/config.json.bak.$(date +%Y%m%d%H%M%S)"
cp -a /etc/xray/config.json "$BACKUP_LAST" 2>/dev/null
sed -i '/#ssws$/a\#$ '"$user $exp"'\
},{"password": "'""$uuid""'","method": "'""$cipher""'","email": "'""$user""'"' /etc/xray/config.json
sed -i '/#ssgrpc$/a\#$ '"$user $exp"'\
},{"password": "'""$uuid""'","method": "'""$cipher""'","email": "'""$user""'"' /etc/xray/config.json
# Lepas lock sebelum validasi/restart (xray -test + restart butuh waktu).
xray_unlock 2>/dev/null || true
# Validasi sebelum restart: sisipan yang merusak JSON tidak boleh mematikan xray.
if command -v xray >/dev/null 2>&1 && ! xray -test -config /etc/xray/config.json >/dev/null 2>&1; then
  echo "❌ config.json tidak valid — perubahan dibatalkan."
  [ -f "$BACKUP_LAST" ] && cp -f "$BACKUP_LAST" /etc/xray/config.json
  read -n 1 -s -r -p "Press any key to back on menu"
  m-ssws
  exit 1
fi
# Dulu nilai ini ditulis ke /tmp/log dan /tmp/log1 (nama tetap, world-
# readable). Dua masalah: (1) user lokal lain bisa membaca password akun,
# (2) penyerang bisa membuat symlink /tmp/log -> /etc/shadow dan `echo >`
# menulis sebagai root. Pakai mktemp + trap agar aman dan selalu dibersihkan.
_ss_tmp="$(mktemp)" || { echo "Gagal membuat file sementara"; exit 1; }
trap 'rm -f "$_ss_tmp"' EXIT
printf '%s:%s\n' "$cipher" "$uuid" > "$_ss_tmp"
shadowsocks_base64e="$(base64 < "$_ss_tmp" | tr -d '\n')"
shadowsockslink="ss://${shadowsocks_base64e}@isi_bug_disini:$tls?path=ss-ws&security=tls&host=${domain}&type=ws&sni=${domain}#${user}"
shadowsockslink1="ss://${shadowsocks_base64e}@isi_bug_disini:$ntls?path=ss-ws&security=none&host=${domain}&type=ws#${user}"
shadowsockslink2="ss://${shadowsocks_base64e}@${domain}:$tls?mode=gun&security=tls&type=grpc&serviceName=ss-grpc&sni=bug.com#${user}"
systemctl restart xray
cat > /home/vps/public_html/ss-$user.txt <<-END
# sadowsok ws
{ 
 "dns": {
    "servers": [
      "8.8.8.8",
      "8.8.4.4"
    ]
  },
 "inbounds": [
   {
      "port": 10808,
      "protocol": "socks",
      "settings": {
        "auth": "noauth",
        "udp": true,
        "userLevel": 8
      },
      "sniffing": {
        "destOverride": [
          "http",
          "tls"
        ],
        "enabled": true
      },
      "tag": "socks"
    },
    {
      "port": 10809,
      "protocol": "http",
      "settings": {
        "userLevel": 8
      },
      "tag": "http"
    }
  ],
  "log": {
    "loglevel": "none"
  },
  "outbounds": [
    {
      "mux": {
        "enabled": true
      },
      "protocol": "shadowsocks",
      "settings": {
        "servers": [
          {
            "address": "$domain",
            "level": 8,
            "method": "$cipher",
            "password": "$uuid",
            "port": 443
          }
        ]
      },
      "streamSettings": {
        "network": "ws",
        "security": "tls",
        "tlsSettings": {
          "allowInsecure": true,
          "serverName": "isi_bug_disini"
        },
        "wsSettings": {
          "headers": {
            "Host": "$domain"
          },
          "path": "/ss-ws"
        }
      },
      "tag": "proxy"
    },
    {
      "protocol": "freedom",
      "settings": {},
      "tag": "direct"
    },
    {
      "protocol": "blackhole",
      "settings": {
        "response": {
          "type": "http"
        }
      },
      "tag": "block"
    }
  ],
  "policy": {
    "levels": {
      "8": {
        "connIdle": 300,
        "downlinkOnly": 1,
        "handshake": 4,
        "uplinkOnly": 1
      }
    },
    "system": {
      "statsOutboundUplink": true,
      "statsOutboundDownlink": true
    }
  },
  "routing": {
    "domainStrategy": "Asls",
"rules": []
  },
  "stats": {}
 }
 
 # sadowsok grpc


{
    "dns": {
    "servers": [
      "8.8.8.8",
      "8.8.4.4"
    ]
  },
 "inbounds": [
   {
      "port": 10808,
      "protocol": "socks",
      "settings": {
        "auth": "noauth",
        "udp": true,
        "userLevel": 8
      },
      "sniffing": {
        "destOverride": [
          "http",
          "tls"
        ],
        "enabled": true
      },
      "tag": "socks"
    },
    {
      "port": 10809,
      "protocol": "http",
      "settings": {
        "userLevel": 8
      },
      "tag": "http"
    }
  ],
  "log": {
    "loglevel": "none"
  },
  "outbounds": [
    {
      "mux": {
        "enabled": true
      },
      "protocol": "shadowsocks",
      "settings": {
        "servers": [
          {
            "address": "$domain",
            "level": 8,
            "method": "$cipher",
            "password": "$uuid",
            "port": 443
          }
        ]
      },
      "streamSettings": {
        "grpcSettings": {
          "multiMode": true,
          "serviceName": "ss-grpc"
        },
        "network": "grpc",
        "security": "tls",
        "tlsSettings": {
          "allowInsecure": true,
          "serverName": "isi_bug_disini"
        }
      },
      "tag": "proxy"
    },
    {
      "protocol": "freedom",
      "settings": {},
      "tag": "direct"
    },
    {
      "protocol": "blackhole",
      "settings": {
        "response": {
          "type": "http"
        }
      },
      "tag": "block"
    }
  ],
  "policy": {
    "levels": {
      "8": {
        "connIdle": 300,
        "downlinkOnly": 1,
        "handshake": 4,
        "uplinkOnly": 1
      }
    },
    "system": {
      "statsOutboundUplink": true,
      "statsOutboundDownlink": true
    }
  },
  "routing": {
    "domainStrategy": "Asls",
"rules": []
  },
  "stats": {}
}
END
# Restart sudah dilakukan setelah validasi di atas; config tidak berubah lagi
# di sini, jadi restart kedua hanya memutus koneksi aktif tanpa manfaat.
service cron restart > /dev/null 2>&1
clear
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m" | tee -a /etc/log-create-shadowsocks.log
echo -e "\\E[0;41;36m        Shadowsocks Account      \E[0m" | tee -a /etc/log-create-shadowsocks.log
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m" | tee -a /etc/log-create-shadowsocks.log
echo -e "Remarks        : ${user}" | tee -a /etc/log-create-shadowsocks.log
echo -e "Domain         : ${domain}" | tee -a /etc/log-create-shadowsocks.log
echo -e "Wildcard       : (bug.com).${domain}" | tee -a /etc/log-create-shadowsocks.log
echo -e "Port TLS       : ${tls}" | tee -a /etc/log-create-shadowsocks.log
echo -e "Port none TLS  : ${ntls}" | tee -a /etc/log-create-shadowsocks.log
echo -e "Port gRPC      : ${tls}" | tee -a /etc/log-create-shadowsocks.log
echo -e "Password       : ${uuid}" | tee -a /etc/log-create-shadowsocks.log
echo -e "Ciphers        : ${cipher}" | tee -a /etc/log-create-shadowsocks.log
echo -e "Network        : ws/grpc" | tee -a /etc/log-create-shadowsocks.log
echo -e "Path           : /ss-ws" | tee -a /etc/log-create-shadowsocks.log
echo -e "ServiceName    : ss-grpc" | tee -a /etc/log-create-shadowsocks.log
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m" | tee -a /etc/log-create-shadowsocks.log
echo -e "Link TLS       : ${shadowsockslink}" | tee -a /etc/log-create-shadowsocks.log
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m" | tee -a /etc/log-create-shadowsocks.log
echo -e "Link none TLS  : ${shadowsockslink1}" | tee -a /etc/log-create-shadowsocks.log
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m" | tee -a /etc/log-create-shadowsocks.log
echo -e "Link gRPC      : ${shadowsockslink2}" | tee -a /etc/log-create-shadowsocks.log
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m" | tee -a /etc/log-create-shadowsocks.log
echo -e "Expired On     : $exp" | tee -a /etc/log-create-shadowsocks.log
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m" | tee -a /etc/log-create-shadowsocks.log
echo "" | tee -a /etc/log-create-shadowsocks.log
read -n 1 -s -r -p "Press any key to back on menu"

m-ssws
