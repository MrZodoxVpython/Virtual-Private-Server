#!/bin/bash
#==========================
#author:Benjamin Engel
#github:MrZodoxVpython
#discord:benjamin.wickman
#tele:MrZodoxVpython
#==========================

# Ambil IP publik dan cek VPS
# Fail-closed: kalau semua sumber gagal, MYIP kosong -> JANGAN lanjut.
# Dulu `grep -w "$MYIP"` dengan MYIP kosong mencocokkan setiap baris "### "
# di ipmini, sehingga gerbang lisensi terbuka (fail-open).
_get_myip() {
    local ip
    for src in https://ipv4.icanhazip.com https://ifconfig.co https://api.ipify.org; do
        ip="$(curl -fsSL --connect-timeout 8 --max-time 15 "$src" 2>/dev/null | tr -d '[:space:]')"
        if printf '%s' "$ip" | grep -qE '^[0-9]{1,3}(\.[0-9]{1,3}){3}$'; then
            printf '%s' "$ip"; return 0
        fi
    done
    return 1
}
MYIP="$(_get_myip)"
echo "Checking VPS"
clear
if [ -z "$MYIP" ]; then
    echo -e "\e[1;31mPermission Denied!\e[0m Tidak dapat mendeteksi IP publik VPS ini."
    echo "Pastikan koneksi internet/DNS berjalan, lalu jalankan menu kembali."
    exit 1
fi

# === Daftar IP berlisensi =====================================================
# Dulu: curl ke GitHub SETIAP kali menu dibuka → repo compromise = kill-switch
# remote (penyerang bisa menghapus/mengubah baris IP kapan saja).
# Sekarang: cache lokal 24 jam + fallback ke cache lama + allowlist lokal.
IPMINI_URL="${IPMINI_URL:-https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/ipmini}"
IPMINI_CACHE="/etc/xray/ipmini"
IPMINI_LOCAL="/etc/xray/ipmini.local"

ipmini_get() {
    local max_age=86400 age tmp
    if [ -s "$IPMINI_CACHE" ]; then
        age=$(( $(date +%s) - $(stat -c %Y "$IPMINI_CACHE" 2>/dev/null || echo 0) ))
        if [ "$age" -lt "$max_age" ]; then
            cat "$IPMINI_CACHE"
            [ -s "$IPMINI_LOCAL" ] && cat "$IPMINI_LOCAL"
            return 0
        fi
    fi
    tmp="$(mktemp)"
    if curl -fsS --connect-timeout 5 --max-time 15 -o "$tmp" "$IPMINI_URL" 2>/dev/null && [ -s "$tmp" ]; then
        mkdir -p "$(dirname "$IPMINI_CACHE")"
        install -m 600 "$tmp" "$IPMINI_CACHE"
        rm -f "$tmp"
        cat "$IPMINI_CACHE"
        [ -s "$IPMINI_LOCAL" ] && cat "$IPMINI_LOCAL"
        return 0
    fi
    rm -f "$tmp"
    # fetch gagal: pakai cache lama (jangan brick VPS sendiri)
    [ -s "$IPMINI_CACHE" ] && cat "$IPMINI_CACHE"
    [ -s "$IPMINI_LOCAL" ] && cat "$IPMINI_LOCAL"
    return 0
}

# Ambil daftar ipmini SEKALI per proses. Sebelumnya ipmini_get dipanggil 4x
# (CekUserIp, Name, PERMISSION, Exp) sehingga tiap buka menu bisa memicu
# hingga 4 request jaringan.
# CATATAN: cache harus diisi di TOP-LEVEL, bukan di dalam fungsi. Fungsi yang
# dipanggil lewat `$(...)` berjalan di subshell, sehingga variabel yang di-set
# di dalamnya hilang saat subshell selesai (cache tidak pernah terpakai).
IPMINI_DATA=""
ipmini_data() {
    printf '%s\n' "$IPMINI_DATA"
}

# Fungsi untuk mengecek user dan IP
CekUserIp() {
    local tmpf
    tmpf="$(mktemp)" || return 0
    ipmini_data > "$tmpf"
    ttl=$(date +%Y-%m-%d)

    while read -r line; do
        [[ $line =~ ^### ]] || continue

        ip=$(echo "$line" | awk '{print $2}')
        user=$(echo "$line" | awk '{print $3}')
        exp=$(echo "$line" | awk '{print $4}')

        # Data ini datang dari file remote (ipmini). Jangan pernah dipakai
        # mentah: $user masuk ke path file, $exp masuk ke `date -d`.
        [[ "$user" =~ ^[A-Za-z0-9._-]{1,64}$ ]] || continue
        [[ "$exp" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || continue

        if [[ "$ip" == "$MYIP" ]]; then
            d1=$(date -d "$exp" +%s 2>/dev/null) || continue
            d2=$(date -d "$ttl" +%s 2>/dev/null) || continue
            exp2=$(( (d1 - d2) / 86400 ))

            if [[ "$exp2" -le 0 ]]; then
                echo "$user" > "/etc/.${user}.ini"
            else
                rm -f "/etc/.${user}.ini" >/dev/null 2>&1
            fi
        fi
    done < "$tmpf"

    rm -f "$tmpf"
}

# Ambil nama dari IP (cocokkan kolom ke-2 secara PERSIS, bukan substring)
IPMINI_DATA="$(ipmini_get)"
Name=$(ipmini_data | awk -v ip="$MYIP" '$2 == ip {print $3; exit}')
if [ -z "$Name" ]; then
    echo -e "\e[1;31mPermission Denied!\e[0m IP ($MYIP) tidak terdaftar di ipmini."
    exit 1
fi
# $Name berasal dari file remote dan dipakai sebagai nama file di bawah.
# Tanpa validasi, nilai seperti "../../etc/cron.d/x" menulis di luar
# /usr/local/etc sebagai root.
if ! [[ "$Name" =~ ^[A-Za-z0-9._-]{1,64}$ ]]; then
    echo -e "\e[1;31mPermission Denied!\e[0m Nama klien di ipmini tidak valid."
    exit 1
fi
mkdir -p /usr/local/etc
echo "$Name" > "/usr/local/etc/.$Name.ini"
CekOne=$(cat "/usr/local/etc/.$Name.ini")

# Fungsi cek expired
CheckExp() {
    if [ -f "/etc/.$Name.ini" ]; then
        CekTwo=$(cat /etc/.$Name.ini)
        if [ "$CekOne" = "$CekTwo" ]; then
            res="Expired"
        fi
    else
        res="Permission Accepted..."
    fi
}

# Fungsi untuk cek izin akses VPS
PERMISSION() {
    # BUG LAMA: $IZIN diambil dari kolom ke-2 baris yang kolom ke-2-nya SAMA
    # dengan $MYIP, lalu dibandingkan "$MYIP" = "$IZIN" -> selalu benar.
    # Perbandingan itu membandingkan nilai dengan dirinya sendiri, jadi
    # gerbangnya tidak pernah menolak (fail-open). Yang benar: pastikan ada
    # baris ipmini yang benar-benar cocok dengan $MYIP.
    local match_ip
    match_ip=$(ipmini_data | awk -v ip="$MYIP" '$2 == ip {print $2; exit}')
    if [ -n "$MYIP" ] && [ -n "$match_ip" ] && [ "$MYIP" = "$match_ip" ]; then
        CheckExp
    else
        res="Permission Denied!"
    fi
    CekUserIp
}

# Warna terminal
red='\e[1;31m'
green='\e[1;32m'
NC='\e[0m'
green() { echo -e "\\033[32;1m${*}\\033[0m"; }
red() { echo -e "\\033[31;1m${*}\\033[0m"; }

# Jalankan cek izin sebelum tampilkan menu
PERMISSION

if [ "$res" = "Permission Denied!" ]; then
    echo -e "${red}Permission Denied!${NC} Your IP ($MYIP) is not authorized to use this script, silahkan hubungi author: tele:@MrZodoxVpython ig:mr.zodoxvpython tele:@tokomard_official discord:@benjaminwickman ig:benjamin.wickman github:MrZodoxVpython shopee:tokomard."
    exit 1
elif [ "$res" = "Expired" ]; then
    echo -e "${red}Access Expired!${NC} Your permission has expired. Please renew your access, silahkan hubungi author: tele:@MrZodoxVpython ig:mr.zodoxvpython tele:@tokomard_official discord:@benjaminwickman ig:benjamin.wickman github:MrZodoxVpython shopee:tokomard."
    exit 1
fi

# Cek status expired
if [ "$res" = "Expired" ]; then
    Exp="\e[36mExpired\033[0m"
else
    Exp=$(ipmini_data | awk -v ip="$MYIP" '$2 == ip {print $4; exit}')
fi

# Variabel warna tambahan
DF='\e[39m'
Bold='\e[1m'
Blink='\e[5m'
yell='\e[33m'
red='\e[31m'
green='\e[32m'
blue='\e[34m'
PURPLE='\e[35m'
cyan='\e[36m'
Lred='\e[91m'
Lgreen='\e[92m'
Lyellow='\e[93m'
BGreen='\e[1;32m'
BYellow='\e[1;33m'
BBlue='\e[1;34m'
BPurple='\e[1;35m'
BCyan='\e[1;36m'
NC='\e[0m'
GREEN='\033[0;32m'
ORANGE='\033[0;33m'
LIGHT='\033[0;37m'

# Informasi VPS
# Guard: file domain bisa belum ada (instalasi belum selesai / cert belum
# terbit). Dulu `cat` mencetak error ke layar setiap menu dibuka.
domain="$(cat /etc/xray/domain 2>/dev/null || cat /etc/v2ray/domain 2>/dev/null)"
[ -z "$domain" ] && domain="(belum diset)"

# Status TLS
# $HOME bisa kosong (cron/systemd/su tanpa -l) -> `find .acme.sh` mencari di
# direktori kerja, bukan /root. Pakai path absolut.
ACME_HOME="${HOME:-/root}/.acme.sh"
[ -d /root/.acme.sh ] && ACME_HOME="/root/.acme.sh"
cert_dir=$(find "$ACME_HOME" -type d -name "*_ecc" 2>/dev/null | grep -F "$domain" | head -n1)
key_file=$(find "$cert_dir" -name "*.key" 2>/dev/null | head -n1)

if [[ -n "$key_file" && -f "$key_file" ]]; then
    # Dulu `stat file | awk 'NR==7'`: nomor baris keluaran `stat` berbeda
    # antar versi coreutils/distro, sehingga modifyTime sering kosong dan
    # `date -d ""` error. Pakai mtime numerik yang stabil.
    modifyTime1=$(stat -c %Y "$key_file" 2>/dev/null || echo 0)
    [ "$modifyTime1" -gt 0 ] || modifyTime1=$(date +%s)
    currentTime=$(date +%s)
    stampDiff=$((currentTime - modifyTime1))
    days=$((stampDiff / 86400))
    remainingDays=$((90 - days))

    if [[ $remainingDays -le 0 ]]; then
        tlsStatus="expired"
    else
        tlsStatus="${remainingDays} hari"
    fi
else
    tlsStatus="not found"
fi
# BUG LAMA: $tlsStatus dihitung di atas tapi tidak pernah dipakai/dicetak,
# jadi status sertifikat TLS tidak pernah terlihat di menu.
tlsLabel="TLS CERT    :"

# Uptime
uptime="$(uptime -p | cut -d " " -f 2-)"

# Penggunaan jaringan
# Nama interface TIDAK selalu eth0 (ens3, enp0s3, venet0, eno1). Dulu
# `vnstat -i eth0` menghasilkan kosong di VPS tersebut -> semua angka trafik
# di menu hilang. Deteksi interface default dari routing table.
iface="$(ip -o -4 route show to default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}')"
[ -z "$iface" ] && iface="$(ls /sys/class/net 2>/dev/null | grep -vE '^(lo|tun|tap|docker|veth|br-)' | head -1)"
[ -z "$iface" ] && iface="eth0"
dtoday="$(vnstat -i $iface | grep "today" | awk '{print $2" "substr ($3, 1, 1)}')"
utoday="$(vnstat -i $iface | grep "today" | awk '{print $5" "substr ($6, 1, 1)}')"
ttoday="$(vnstat -i $iface | grep "today" | awk '{print $8" "substr ($9, 1, 1)}')"
dyest="$(vnstat -i $iface | grep "yesterday" | awk '{print $2" "substr ($3, 1, 1)}')"
uyest="$(vnstat -i $iface | grep "yesterday" | awk '{print $5" "substr ($6, 1, 1)}')"
tyest="$(vnstat -i $iface | grep "yesterday" | awk '{print $8" "substr ($9, 1, 1)}')"
dmon="$(vnstat -i $iface -m | grep "$(date +"%b '%y")" | awk '{print $3" "substr ($4, 1, 1)}')"
umon="$(vnstat -i $iface -m | grep "$(date +"%b '%y")" | awk '{print $6" "substr ($7, 1, 1)}')"
tmon="$(vnstat -i $iface -m | grep "$(date +"%b '%y")" | awk '{print $9" "substr ($10, 1, 1)}')"
# Tanpa vnstat, 9 baris di atas masing-masing mencetak "command not found"
# ke layar setiap kali menu dibuka. Kosongkan saja.
if ! command -v vnstat >/dev/null 2>&1; then
    dtoday=""; utoday=""; ttoday=""; dyest=""; uyest=""; tyest=""
    dmon=""; umon=""; tmon=""
fi

# CPU dan Memori
cname=$(awk -F: '/model name/ {name=$2} END {print name}' /proc/cpuinfo)
cores=$(awk -F: '/model name/ {core++} END {print core}' /proc/cpuinfo)
freq=$(awk -F: ' /cpu MHz/ {freq=$2} END {print freq}' /proc/cpuinfo)
tram=$(free -m | awk 'NR==2 {print $2}')
uram=$(free -m | awk 'NR==2 {print $3}')
fram=$(free -m | awk 'NR==2 {print $4}')

# Informasi tanggal dan lokasi
DAY=$(date +%A)
DATE=$(date +%m/%d/%Y)
DATE2=$(date -R | cut -d " " -f -5)
# Timeout wajib: dua panggilan ini dijalankan SETIAP kali menu dibuka.
# Tanpa timeout, menu bisa menggantung >30 detik bila salah satu situs lambat.
IPVPS=$(curl -s --connect-timeout 5 --max-time 8 ifconfig.me 2>/dev/null)
[ -z "$IPVPS" ] && IPVPS="$MYIP"
LOC=$(curl -s --connect-timeout 5 --max-time 8 ifconfig.co/country 2>/dev/null)
[ -z "$LOC" ] && LOC="Unknown"

# Tampilan informasi
clear
# Ambil OS secara fleksibel
if command -v hostnamectl >/dev/null 2>&1; then
    OS_INFO=$(hostnamectl | grep "Operating System" | cut -d ':' -f2- | sed 's/^ *//')
fi

if [ -z "$OS_INFO" ] && [ -f /etc/os-release ]; then
    OS_INFO=$(grep '^PRETTY_NAME=' /etc/os-release | cut -d= -f2 | tr -d '"')
fi

if [ -z "$OS_INFO" ]; then
    OS_INFO="Unknown"
fi

# === Fungsi Restore via Key === #
    restore_via_key() {
    clear
 #===================++++===================#
# AUTHOR    : BENJAMIN.WICKMAN
# TELEGRAM  : MrZodoxVpython
# DISCORD   : benjaminwickman
# INSTA     : benjamin.wickman
# SUPPORTER : TOKOMARD
#===================++++===================#

CONFIG_FILE="/etc/xray/config.json"

read -rp "Masukkan KEY (UUID/PASSWORD): " KEY
read -rp "Masukkan Username/Email: " USER
read -rp "Masukkan Tanggal Expired (format: YYYY-MM-DD): " EXP
read -rp "Masukkan Protokol (vmess/vless/trojan/ss): " PROTOCOL

# ===== Validasi input dasar =====
if [[ -z "$KEY" || -z "$USER" || -z "$EXP" || -z "$PROTOCOL" ]]; then
  echo "❌ Input tidak lengkap. Silakan isi semua data."
  exit 1
fi

# Validasi WAJIB: KEY/USER/EXP disisipkan ke config.json lewat `sed`, dan
# config.json adalah file JSON yang dibaca xray. Satu newline di $USER sudah
# cukup untuk menyisipkan baris/tag palsu; tanda kutip memutus JSON sehingga
# xray gagal start dan SEMUA akun mati.
if ! [[ "$USER" =~ ^[A-Za-z0-9._-]{1,64}$ ]]; then
  echo "❌ Username hanya boleh huruf/angka/titik/underscore/strip (maks 64)."
  exit 1
fi
if ! [[ "$KEY" =~ ^[A-Za-z0-9-]{8,64}$ ]]; then
  echo "❌ KEY harus UUID atau string alfanumerik 8-64 karakter."
  exit 1
fi
if ! [[ "$EXP" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || ! date -d "$EXP" &>/dev/null; then
  echo "❌ Format tanggal salah. Gunakan format YYYY-MM-DD."
  exit 1
fi

# ===== Pemetaan protokol ke tag di config.json =====
declare -A PROTOCOL_TAGS=(
  ["vmess"]="vmess vmessgrpc"
  ["vless"]="vless vlessgrpc"
  ["ss"]="ssws ssgrpc"
  ["trojan"]="trojanws trojangrpc"
)

# Pastikan protokol valid
if [[ -z "${PROTOCOL_TAGS[$PROTOCOL]}" ]]; then
  echo "❌ Protokol tidak dikenali. Gunakan salah satu: vmess, vless, trojan, ss"
  exit 1
fi

# ===== Siapkan COMMENT_PREFIX dan JSON_ENTRY (dengan awalan '},') =====
case "$PROTOCOL" in
  vmess)
    COMMENT_PREFIX="###"
    JSON_ENTRY="        },{\"id\": \"$KEY\", \"alterId\": 0,\"email\": \"$USER\""
    TAG_LIST=( ${PROTOCOL_TAGS[$PROTOCOL]} )
    ;;
  vless)
    COMMENT_PREFIX="#&"
    JSON_ENTRY="        },{\"id\": \"$KEY\",\"email\": \"$USER\""
    TAG_LIST=( ${PROTOCOL_TAGS[$PROTOCOL]} )
    ;;
  ss) # ==== Make prefix one way with the protocol ss comment ====
    COMMENT_PREFIX="#$"
    JSON_ENTRY="        },{\"method\": \"aes-128-gcm\", \"password\": \"$KEY\", \"email\": \"$USER\""
    TAG_LIST=( ${PROTOCOL_TAGS[$PROTOCOL]} )
    ;;
  trojan)
    COMMENT_PREFIX="#!"
    JSON_ENTRY="        },{\"password\": \"$KEY\",\"email\": \"$USER\""
    TAG_LIST=( ${PROTOCOL_TAGS[$PROTOCOL]} )
    ;;
esac

# ===== Lock config.json =====
# Menu 7 juga melakukan read-modify-write pada config.json. Tanpa lock,
# penambahan akun di sini bisa bertabrakan dengan cron auto-locked atau
# add-*.sh yang berjalan bersamaan -> akun saling menimpa.
# Helper bisa belum terpasang pada instalasi lama: fallback no-op agar
# menu 7 tidak mati dengan "command not found".
if [ -r /usr/local/lib/vps-update/xray-lock.sh ]; then
    . /usr/local/lib/vps-update/xray-lock.sh
fi
command -v xray_lock   >/dev/null 2>&1 || xray_lock()   { return 0; }
command -v xray_unlock >/dev/null 2>&1 || xray_unlock() { return 0; }
xray_lock 30 || { echo "❌ Gagal mengambil lock config.json."; exit 1; }

# ===== Backup config.json =====
#replaced the 1 file only with the latest backup config json
cp "$CONFIG_FILE" "${CONFIG_FILE}.bak"
#make another config.json file backup and date
#cp "$CONFIG_FILE" "${CONFIG_FILE}.bak-$(date +%Y%m%d%H%M%S)"

# ===== Fungsi menyisipkan ke satu tag =====
insert_into_tag() {
  local TAG="$1"
  local LINE_NUM

  # Cari baris tag yang PERSIS "#TAG" (hindari #vmess cocok dengan #vmessgrpc)
  LINE_NUM=$(grep -nx "#${TAG}" "$CONFIG_FILE" | cut -d: -f1 | head -n1)
  if [[ -n "$LINE_NUM" ]]; then
    local INSERT_LINE=$(( LINE_NUM + 1 ))
    local COMMENT_LINE="        ${COMMENT_PREFIX} $USER $EXP"

    # Dulu `sed -i "${INSERT_LINE}i ${COMMENT_LINE}"`: isi variabel masuk ke
    # SCRIPT sed, jadi karakter seperti / \ & dan newline mengubah arti
    # perintah. Sekarang sisipkan lewat awk dengan variabel -v (literal).
    awk -v ln="$INSERT_LINE" -v c="$COMMENT_LINE" -v j="$JSON_ENTRY" '
      NR==ln { print c; print j }
      { print }
    ' "$CONFIG_FILE" > "${CONFIG_FILE}.tmp" && mv "${CONFIG_FILE}.tmp" "$CONFIG_FILE"

    echo "✅ Disisipkan di #${TAG}"
  else
    echo "⚠  Tag #${TAG} tidak ditemukan di config.json"
  fi
}

# ===== Sisipkan ke setiap tag yang terdaftar =====
for TAG in "${TAG_LIST[@]}"; do
  insert_into_tag "$TAG"
done

# Verifikasi akhir: config.json harus tetap diterima xray, kalau tidak
# xray akan gagal start dan SEMUA akun (bukan hanya yang baru) ikut mati.
# CATATAN: config.json SENGAJA memuat baris komentar '#', jadi `python3
# json.load` SELALU menolaknya dan membuat menu 7 rollback setiap kali.
# Validasi yang benar adalah `xray run -test`, dengan jq/python hanya
# sebagai cadangan bila xray tidak terpasang.
_validate_cfg() {
  if command -v xray >/dev/null 2>&1; then
    xray run -test -config "$1" >/dev/null 2>&1
    return $?
  fi
  if command -v python3 >/dev/null 2>&1; then
    python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "$1" 2>/dev/null
    return $?
  fi
  return 0
}
if ! _validate_cfg "$CONFIG_FILE"; then
  echo "❌ config.json menjadi TIDAK VALID. Mengembalikan backup..."
  cp "${CONFIG_FILE}.bak" "$CONFIG_FILE"
  echo "   Perubahan dibatalkan."
  exit 1
fi

echo "✅ Akun $PROTOCOL berhasil ditambahkan untuk user $USER (expired $EXP)."
# Lepas lock sebelum restart: restart butuh waktu dan tidak perlu menahan
# writer lain selama itu.
xray_unlock 2>/dev/null || true
systemctl restart xray 2>/dev/null && echo "✅ xray direstart."

}


# Tampilkan menu utama
clear

# Header ultra epic dengan ASCII art dan warna
echo -e "\e[1;96m     ____  _____ _   _     _   _    __  __ ___ _   _  \e[0m"
echo -e "\e[1;95m    | __ )| ____| \ | |   | | / \  |  \/  |_ _| \ | | \e[0m"
echo -e "\e[1;92m    |  _ \|  _| |  \| |_  | |/ _ \ | |\/| || ||  \| | \e[0m"
echo -e "\e[1;96m    | |_) | |___| |\  | |_| / ___ \| |  | || || |\  | \e[0m"
echo -e "\e[1;96m    |____/|_____|_| \_|\___/_/   \_\_|  |_|___|_| \_| \e[0m"
echo ""

# VPS Info Box
echo -e "\e[1;91m┌────────────────────────────────────────────────────────┐"
echo -e "│    \e[1;0m     🔥🔥🔥 𝐕𝐏𝐒 𝐈𝐍𝐅𝐎 𝐁𝐘 𝐁𝐄𝐍𝐉𝐀𝐌𝐈𝐍-𝐃𝐄𝐕 🔥🔥🔥\e[1;91m         │"
echo -e "├────────────────────────────────────────────────────────┤"              
echo -e "│  \e[1;93mOS          :\e[0m $OS_INFO"
echo -e "│  \e[1;93mUPTIME      :\e[0m $uptime"
echo -e "│  \e[1;93mPUBLIC IP   :\e[0m $IPVPS"
echo -e "│  \e[1;93mCOUNTRY     :\e[0m $LOC"
echo -e "│  \e[1;93mDOMAIN      :\e[0m $domain"
echo -e "│  \e[1;93mDATE & TIME :\e[0m $DATE2"
echo -e "│  \e[1;93m$tlsLabel\e[0m $tlsStatus"
echo -e "└────────────────────────────────────────────────────────┘"

# RAM Info Box
# Hitung panjang teks
used_label="RAM USED  :"
total_label="RAM TOTAL :"
uram_text="${uram} MB"
tram_text="${tram} MB"
# Maksimal panjang isi (label + value)
line1_len=$(( ${#used_label} + ${#uram_text} ))
line2_len=$(( ${#total_label} + ${#tram_text} ))
# Tentukan panjang maksimum isi dari kedua baris
max_len=$(( line1_len > line2_len ? line1_len : line2_len ))
# Lebar dalam kotak HARUS sama dengan baris isi di bawah:
#   "║  " + 10 (label) + " " + (max_len-10) + 34 spasi = max_len + 37
# BUG LAMA: `seq 10 $total_width` menghasilkan (total_width-9) karakter,
# sehingga garis atas/bawah tidak pernah sepanjang isi (dan kosong bila < 10).
inner_width=$(( max_len + 37 ))
[ "$inner_width" -lt 1 ] && inner_width=1
top_line=$(printf '═%.0s' $(seq 1 "$inner_width"))
# Tampilkan RAM Info Box dengan lebar fleksibel
echo -e "\n\e[1;38;5;198m                   ⚔  𝐑𝐀𝐌 𝐈𝐍𝐅𝐎  ⚔\e[0m"
echo -e "\e[1;91m╔$top_line╗\e[0m"
printf "║  \e[1;96m%-10s\e[0m %-*s                                  ║\n" "$used_label" "$((max_len - ${#used_label}))" "$uram_text"
printf "║  \e[1;96m%-10s\e[0m %-*s                                  ║\n" "$total_label" "$((max_len - ${#total_label}))" "$tram_text"
echo -e "\e[1;91m╚$top_line╝\e[0m"
#echo -e "\n\e[1;38;5;198m                   ⚔  𝐑𝐀𝐌 𝐈𝐍𝐅𝐎  ⚔\e[0m"
#echo -e "\e[1;91m╔════════════════════════════════════════════════════════╗\e[0m"
#echo -e "║  \e[1;96mRAM USED  :\e[0m ${uram} MB                                    ║"
#echo -e "║  \e[1;96mRAM TOTAL :\e[0m ${tram} MB                                  ║"
#echo -e "╚════════════════════════════════════════════════════════╝"

# Main Menu Box
echo ""
echo -e "\e[1;38;5;198m                  ⚔  𝐌𝐀𝐈𝐍 𝐌𝐄𝐍𝐔  ⚔\e[0m"
echo -e "\e[1;95m╔════════════════════════════════════════════════════════╗\e[0m"
echo -e "║  \e[1;93m1\e[0m  : Menu SSH                                         ║"
echo -e "║  \e[1;93m2\e[0m  : Menu Vmess                                       ║"
echo -e "║  \e[1;93m3\e[0m  : Menu Vless                                       ║"
echo -e "║  \e[1;93m4\e[0m  : Menu Trojan                                      ║"
echo -e "║  \e[1;93m5\e[0m  : Menu Shadowsocks                                 ║"
echo -e "║  \e[1;93m6\e[0m  : Menu Account Controls                            ║"
echo -e "║  \e[1;93m7\e[0m  : Menu Force Create Account                        ║"
echo -e "║  \e[1;93m8\e[0m  : Menu Web Admin                                   ║"
echo -e "║  \e[1;93m9\e[0m  : Menu System                                      ║"
echo -e "║  \e[1;93m10\e[0m : Reboot                                           ║"
echo -e "║  \e[1;93m11\e[0m : Update Script                                    ║"
echo -e "║  \e[1;93mc\e[0m  : Clear Cache                                      ║"
echo -e "║  \e[1;93mb\e[0m  : Backup Account                                   ║"
echo -e "║  \e[1;93mr\e[0m  : Restore Account                                  ║"
echo -e "║  \e[1;93mx\e[0m  : Exit                                             ║"
echo -e "╚════════════════════════════════════════════════════════╝"

# User Info Box
echo ""
echo -e "\e[1;38;5;198m           ⚔  𝐔𝐋𝐓𝐑𝐀 𝐄𝐏𝐈𝐂 𝐔𝐒𝐄𝐑 𝐈𝐍𝐅𝐎  ⚔\e[0m"
echo -e "\e[1;35m╔════════════════════════════════════════════════════════╗\e[0m"
printf "║  \e[1;92mClient Name : %-43s\e[0m\n" "$Name"
printf "║  \e[1;92mExpired     : %-43s\e[0m\n" "$Exp"
echo -e "\e[1;35m╚════════════════════════════════════════════════════════╝\e[0m"


# Footer ASCII art
echo ""
echo -e "\e[1;0m         --------𝐁𝐄𝐍𝐉𝐀𝐌𝐈𝐍-𝐗-𝐓𝐎𝐊𝐎𝐌𝐀𝐑𝐃-𝐃𝐄𝐕--------\e[0m"
echo ""



# Input menu
# Tanpa TTY, `read` langsung EOF dan case jatuh ke `*)` -> rekursi tanpa
# henti (stack overflow / hang) saat dipanggil cron atau ssh non-interaktif.
if [ ! -t 0 ]; then
  echo "Menu butuh terminal interaktif." >&2
  exit 1
fi
# `read` yang gagal (EOF / Ctrl-D) juga membuat loop tak berujung.
# Dulu `exec bash "$0"` di cabang `*)` menumpuk proses baru terus-menerus;
# sekarang cukup ulangi loop di proses yang sama.
while true; do
  read -p " Select menu :  " benjaminwickman || { echo ""; exit 0; }
  echo -e ""

  case $benjaminwickman in
  1) clear ; m-sshovpn ;;
  2) clear ; m-vmess ;;
  3) clear ; m-vless ;;
  4) clear ; m-trojan ;;
  5) clear ; m-ssws ;;
  6) clear
     # File ini dipasang oleh update.sh. Pada instalasi lama/belum update,
     # file belum ada -> menu hanya mencetak "No such file or directory".
     if [ -x /etc/xray/auto-lock.sh ]; then
         /etc/xray/auto-lock.sh
     elif [ -x /usr/bin/auto-lock ]; then
         /usr/bin/auto-lock
     else
         echo "❌ /etc/xray/auto-lock.sh belum terpasang."
         echo "   Jalankan menu 11 (Update Script) lebih dulu."
         read -n 1 -s -r -p "Press any key to back on menu"
     fi ;;  # <-- Tambahan baru untuk account control by MrZodoxVpython X Benjamin.Wickman
  7) clear ; restore_via_key ;;    # <-- Tambahan baru untuk restore via key by BenjaminZodox
  8) clear ; webadmin ;;
  9) clear ; m-system ;;
  10) clear ; /sbin/reboot ;;
  11) clear ; update ;;
  c) clear ; clearcache ;;
  b) clear ; backup ;;
  r) clear ; restore ;;
  x) exit 0 ;;
  *) echo "Input yang anda berikan tidak tersedia di script!" ; sleep 2 ;;
  esac
done
