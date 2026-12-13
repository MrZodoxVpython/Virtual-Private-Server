#!/bin/bash
#===================++++===================#
# AUTHOR    : BENJAMIN.WICKMAN
# TELEGRAM  : MrZodoxVpython
# DISCORD   : benjaminwickman
# INSTA     : benjamin.wickman
# SUPPORTER : TOKOMARD
#===================++++===================#
# Warna output
GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

# Cek permission IP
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
# Cek permission IP — cache lokal 24 jam (dulu fetch GitHub tiap run = kill-switch remote)
IPMINI_CACHE="/etc/xray/ipmini"
if [ ! -s "$IPMINI_CACHE" ] || [ $(( $(date +%s) - $(stat -c %Y "$IPMINI_CACHE" 2>/dev/null || echo 0) )) -gt 86400 ]; then
    mkdir -p /etc/xray
    if curl -fsS --connect-timeout 5 --max-time 15 -o "${IPMINI_CACHE}.tmp" \
         "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/ipmini" 2>/dev/null; then
        install -m 600 "${IPMINI_CACHE}.tmp" "$IPMINI_CACHE"
    fi
    rm -f "${IPMINI_CACHE}.tmp"
fi
# Fail-closed: `grep -w ""` mencocokkan SEMUA baris, jadi MYIP kosong
# (jaringan/DNS gagal) membuat gerbang lisensi TERBUKA. Tolak lebih dulu,
# lalu cocokkan kolom ke-2 secara persis (bukan substring).
if [ -z "$MYIP" ]; then
    echo -e "${RED}Permission Denied!${NC} IP publik tidak terdeteksi."
    exit 0
fi
IZIN=$(awk -v ip="$MYIP" '$2 == ip {print; exit}' "$IPMINI_CACHE" 2>/dev/null)
if [ -s /etc/xray/ipmini.local ]; then
    IZIN="${IZIN}$(awk -v ip="$MYIP" '$2 == ip {print; exit}' /etc/xray/ipmini.local 2>/dev/null)"
fi
if [[ -z "$IZIN" ]]; then
    echo -e "${RED}Permission Denied!${NC}"
    exit 0
fi

echo -e "${GREEN}Permission Accepted...${NC}"
clear

# Waktu sekarang dikurangi 10 dan 1 menit (format YYYY/MM/DD HH:MM:SS tanpa mikrodetik)
time_10min_ago=$(date -d '10 minutes ago' '+%Y/%m/%d %H:%M:%S')
time_1min_ago=$(date -d '1 minutes ago' '+%Y/%m/%d %H:%M:%S')

echo "-----------------------------------------"
echo "----------=[ User VLESS Aktif ]=----------"
echo "-----------------------------------------"

vless_users=()

# Ambil list user VLESS dari config.json (tag #& username)
while IFS= read -r user; do
    if [[ -n "$user" ]]; then
        vless_users+=("$user")
        # Cek aktif dalam 1 menit terakhir dengan hilangkan mikrodetik di log
        is_active=$(awk -v user="$user" -v start="$time_1min_ago" '
        {
            split($2, t, ".")
            timestamp = $1 " " t[1]
            if (timestamp > start && $0 ~ "email: " user) {
                print "yes"; exit
            }
        }' /var/log/xray/access.log)

        if [[ "$is_active" == "yes" ]]; then
            status="${GREEN}Aktif${NC}"
        else
            status="${RED}Tidak Aktif${NC}"
        fi

        echo -e " $(printf '%-20s' "$user") [$status]"
    fi
done < <(grep -oP '^#&\s+\K\S+' /etc/xray/config.json | sort -u)

echo "-----------------------------------------"
echo "------=[ Detail Login User VLESS ]=-------"
echo "-----------------------------------------"

found_any=0

for user in "${vless_users[@]}"; do
    # Ambil log koneksi user dalam 10 menit terakhir, hilangkan mikrodetik
    user_lines=$(awk -v user="$user" -v start="$time_10min_ago" '
    {
        split($2, t, ".")
        timestamp = $1 " " t[1]
        if (timestamp > start && $0 ~ "email: " user) print $0
    }' /var/log/xray/access.log | tail -40)

    if [[ -n "$user_lines" ]]; then
        found_any=1
        echo "User : $user"
        echo "$user_lines" | awk '
        {
            split($3, ip_port, ":");
            client_ip = ip_port[1];
            proto_field = $5;
            split(proto_field, proto_parts, ":");
            proto = proto_parts[1];
            host = proto_parts[2];
            port = proto_parts[3];
            printf " %s - Protocol: %s - Host: %s - Port: %s\n", client_ip, proto, host, port;
        }'
        echo "-----------------------------------------"
    fi
done

if [[ $found_any -eq 0 ]]; then
    echo "Tidak ada koneksi aktif yang ditemukan untuk user VLESS dalam 10 menit terakhir."
fi

echo ""
echo "Lihat access.log Xray secara real-time?"
echo "1) Ya, buka dengan less"
read -n 1 -s -r -p "Pilih [1] atau tekan tombol lain untuk keluar: " choice

if [[ "$choice" == "1" ]]; then
    echo ""
    echo -e "${GREEN}Membuka log: Tekan Ctrl+C untuk berhenti, lalu tekan q untuk kembali ke menu.${NC}"
    sleep 2
    less +F /var/log/xray/access.log
fi
