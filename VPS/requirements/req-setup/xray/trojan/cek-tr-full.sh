#!/bin/bash
#BENJAMIN-WICKMAN
#TOKOMARD
#MRZODOXVPYTHON

# Warna
RED='\033[0;31m'; NC='\033[0m'; GREEN='\033[0;32m'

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
echo "Checking VPS..."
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

# Ambil user Trojan
trojan_users=($(grep -oP '^#!\s+\K\S+' /etc/xray/config.json | sort -u))

echo "-----------------------------------------"
echo "---------=[ Trojan User Login ]=---------"
echo "-----------------------------------------"

found_any=0

for user in "${trojan_users[@]}"; do
    # Cari di access.log semua koneksi yang pakai user ini
    user_lines=$(grep -w "email: $user" /var/log/xray/access.log)

    if [[ -n "$user_lines" ]]; then
        found_any=1
        echo "User : $user"
        # Print IP - Protocol - Host - Port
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
        }' | sort | uniq
        echo "-----------------------------------------"
    fi
done

if [[ $found_any -eq 0 ]]; then
    echo "Tidak ada koneksi aktif yang ditemukan untuk user Trojan."
fi

# Cari IP lain yang tidak terkait user Trojan
# Ambil semua IP client unik di access.log
all_ips=($(awk '{split($3,a,":"); print a[1]}' /var/log/xray/access.log | sort -u))

# Ambil IP dari user Trojan
trojan_ips=($(grep -w -E "$(IFS=\|; echo "${trojan_users[*]}")" /var/log/xray/access.log | awk '{split($3,a,":"); print a[1]}' | sort -u))

# Cari IP yang ada di all_ips tapi tidak di trojan_ips
other_ips=()
for ip in "${all_ips[@]}"; do
    skip=0
    for tip in "${trojan_ips[@]}"; do
        if [[ "$ip" == "$tip" ]]; then
            skip=1
            break
        fi
    done
    if [[ $skip -eq 0 ]]; then
        other_ips+=("$ip")
    fi
done

echo "Other IPs (tidak terkait user Trojan):"
if [[ ${#other_ips[@]} -eq 0 ]]; then
    echo "Tidak ada IP lain yang aktif."
else
    printf "%5s  %s\n" "No." "IP Address"
    for i in "${!other_ips[@]}"; do
        printf "%5d  %s\n" $((i+1)) "${other_ips[$i]}"
    done
fi

echo "-----------------------------------------"

read -n 1 -s -r -p "Press any key to back on menu"
m-trojan
