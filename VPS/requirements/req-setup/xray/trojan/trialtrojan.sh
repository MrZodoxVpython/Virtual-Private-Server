#!/bin/bash
domain=$(cat /etc/xray/domain)
tls="443"
ntls="80"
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
# Kunci config: cron auto-lock bisa menulis bersamaan.
. /usr/local/lib/vps-update/xray-lock.sh 2>/dev/null || true
command -v xray_lock   >/dev/null 2>&1 || xray_lock()   { return 0; }
command -v xray_unlock >/dev/null 2>&1 || xray_unlock() { return 0; }
xray_lock 30 || exit 1
sed -i '/#trojanws$/a\#! '"$user $exp"'\
},{"password": "'""$uuid""'","email": "'""$user""'"' /etc/xray/config.json
sed -i '/#trojangrpc$/a\#! '"$user $exp"'\
},{"password": "'""$uuid""'","email": "'""$user""'"' /etc/xray/config.json

xray_unlock 2>/dev/null || true
config_validate_restart || { read -n 1 -s -r -p "Press any key to back on menu"; exit 1; }
trojanlink1="trojan://${uuid}@${domain}:${tls}?mode=gun&security=tls&type=grpc&serviceName=trojan-grpc&sni=bug.com#${user}"
trojanlink="trojan://${uuid}@isi_bug_disini:${tls}?path=%2Ftrojan-ws&security=tls&host=${domain}&type=ws&sni=${domain}#${user}"
trojanlink2="trojan://${uuid}@isi_bug_disini:${ntls}?path=%2Ftrojan-ws&security=tls&host=${domain}&type=ws#${user}"
clear
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[0;41;36m           TRIAL TROJAN           \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Remarks        : ${user}"
echo -e "Host/IP        : ${domain}"
echo -e "Wildcard       : (bug.com).${domain}"
echo -e "Port TLS       : ${tls}"
echo -e "Port none TLS  : ${ntls}"
echo -e "Port gRPC      : ${tls}"
echo -e "Key            : ${uuid}"
echo -e "Path           : /trojan-ws"
echo -e "ServiceName    : trojan-grpc"
echo -e "Expired On     : $exp"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Link TLS       : ${trojanlink}"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Link none TLS  : ${trojanlink2}"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "Link gRPC      : ${trojanlink1}"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo ""
read -n 1 -s -r -p "Press any key to back on menu"
echo -e "User : $user\nUUID : $uuid\nDomain : $domain\nTLS : $tls\nExpired : $exp\n------" >> /etc/log-create-trojan.log
m-trojan
