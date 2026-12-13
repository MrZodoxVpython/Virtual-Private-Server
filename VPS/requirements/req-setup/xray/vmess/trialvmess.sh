#!/bin/bash
domain=$(cat /etc/xray/domain)
tls="443"
none="80"
# --- Helper: nama trial unik + config aman -------------------------------
# Dulu: `user=trial` + 4 karakter dari 13 simbol (X-Z0-9) = hanya 28561
# kemungkinan. Setelah beberapa ratus akun trial, tabrakan nama hampir pasti
# dan dua pengguna berbagi akun yang sama. Sekarang 6 karakter alfanumerik
# (62^6) dan dipastikan belum ada di config.json.
gen_trial_user() {
    local u n=0
    while :; do
        u="trial$(tr -dc 'a-zA-Z0-9' </dev/urandom | head -c6)"
        [ -z "$u" ] && continue
        # 2>/dev/null: bila file tidak terbaca, jangan cemari layar dengan
        # "Permission denied" — cukup anggap nama belum dipakai.
        if [ -f /etc/xray/config.json ] && grep -qw -- "$u" /etc/xray/config.json 2>/dev/null; then
            n=$((n+1)); [ "$n" -ge 20 ] && break; continue
        fi
        printf '%s' "$u"; return 0
    done
    printf 'trial%s' "$(date +%s | tail -c 7)"
}

# Backup config SEBELUM diubah.
config_backup() {
    [ -f /etc/xray/config.json ] || { echo "❌ /etc/xray/config.json tidak ditemukan."; return 1; }
    cp -f /etc/xray/config.json /etc/xray/config.json.bak 2>/dev/null
    return 0
}

# VALIDASI config lalu restart. Dulu `systemctl restart xray` dipanggil
# langsung: kalau penyisipan JSON gagal (tag tidak ada / file rusak), xray
# mati dan SEMUA akun down tanpa pesan yang jelas.
config_validate_restart() {
    local cfg="/etc/xray/config.json"
    if command -v xray >/dev/null 2>&1; then
        if ! xray -test -config "$cfg" >/dev/null 2>&1; then
            echo "❌ config.json tidak valid — perubahan dibatalkan."
            [ -f "${cfg}.bak" ] && cp -f "${cfg}.bak" "$cfg"
            return 1
        fi
    elif command -v python3 >/dev/null 2>&1; then
        if ! python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "$cfg" 2>/dev/null; then
            echo "❌ config.json tidak valid — perubahan dibatalkan."
            [ -f "${cfg}.bak" ] && cp -f "${cfg}.bak" "$cfg"
            return 1
        fi
    fi
    systemctl restart xray >/dev/null 2>&1
    return 0
}

user="$(gen_trial_user)"
uuid=$(cat /proc/sys/kernel/random/uuid)
masaaktif=1
# Backup dulu: kalau penyisipan di bawah gagal, config asli bisa dipulihkan.
config_backup || { read -n 1 -s -r -p "Press any key to back on menu"; exit 1; }
exp=`date -d "$masaaktif days" +"%Y-%m-%d"`
# Helper lock mungkin belum terpasang (instalasi lama, atau
# ins-xray.sh versi lama). Tanpa fallback ini `xray_lock` menjadi
# command-not-found dan `|| exit 1` mematikan menu add/del akun.
if [ -r /usr/local/lib/vps-update/xray-lock.sh ]; then
    . /usr/local/lib/vps-update/xray-lock.sh
fi
command -v xray_lock   >/dev/null 2>&1 || xray_lock()   { return 0; }
command -v xray_unlock >/dev/null 2>&1 || xray_unlock() { return 0; }
xray_lock 30 || exit 1
sed -i '/#vmess$/a\### '"$user $exp"'\
},{"id": "'""$uuid""'","alterId": '"0"',"email": "'""$user""'"' /etc/xray/config.json
exp=`date -d "$masaaktif days" +"%Y-%m-%d"`
sed -i '/#vmessgrpc$/a\### '"$user $exp"'\
},{"id": "'""$uuid""'","alterId": '"0"',"email": "'""$user""'"' /etc/xray/config.json
asu=`cat<<EOF
      {
      "v": "2",
      "ps": "${user}",
      "add": "${domain}",
      "port": "443",
      "id": "${uuid}",
      "aid": "0",
      "net": "ws",
      "path": "/vmess",
      "type": "none",
      "host": "",
      "tls": "tls"
}
EOF`
ask=`cat<<EOF
      {
      "v": "2",
      "ps": "${user}",
      "add": "${domain}",
      "port": "80",
      "id": "${uuid}",
      "aid": "0",
      "net": "ws",
      "path": "/vmess",
      "type": "none",
      "host": "",
      "tls": "none"
}
EOF`
grpc=`cat<<EOF
      {
      "v": "2",
      "ps": "${user}",
      "add": "${domain}",
      "port": "443",
      "id": "${uuid}",
      "aid": "0",
      "net": "grpc",
      "path": "vmess-grpc",
      "type": "none",
      "host": "",
      "tls": "tls"
}
EOF`
# (dihapus) tiga baris vmess_base64x membaca $vmess_json1/2/3 yang tidak
# pernah didefinisikan -> hanya menghasilkan string kosong yang tidak dipakai.
vmesslink1="vmess://$(echo $asu | base64 -w 0)"
vmesslink2="vmess://$(echo $ask | base64 -w 0)"
vmesslink3="vmess://$(echo $grpc | base64 -w 0)"
xray_unlock 2>/dev/null || true
config_validate_restart || { read -n 1 -s -r -p "Press any key to back on menu"; exit 1; }
service cron restart > /dev/null 2>&1
clear


echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[0;41;36m       Trial Mmess      \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Remarks        : ${user}"
echo -e "Domain         : ${domain}"
echo -e "Wildcard       : (bug.com).${domain}"
echo -e "Port TLS       : ${tls}"
echo -e "Port none TLS  : ${none}"
echo -e "Port gRPC      : ${tls}"
echo -e "id             : ${uuid}"
echo -e "alterId        : 0"
echo -e "Security       : auto"
echo -e "Network        : ws"
echo -e "Path           : /vmess"
echo -e "ServiceName    : vmess-grpc"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Link TLS       : ${vmesslink1}"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Link none TLS  : ${vmesslink2}"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Link gRPC      : ${vmesslink3}"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Expired On     : $exp"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo ""

read -n 1 -s -r -p "Press any key to back on menu"

m-vmess
