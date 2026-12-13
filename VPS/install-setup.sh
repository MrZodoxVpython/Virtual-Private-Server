#!/bin/bash
#TOKOMARD-X-BENJAMINWCIKMAN-MRZODOXVPYTHON

# --- Initial Cleanup & Preparation ---
cd ~
clear

# Root check HARUS sebelum apa pun yang merusak (dulu `rm -rf install-setup.sh`
# dijalankan lebih dulu; kalau bukan root, installer hilang tanpa hasil).
if [ "${EUID}" -ne 0 ]; then
  echo -e "\e[1;31mRun this script as root!\e[0m"
  sleep 5
  exit 1
fi
rm -rf install-setup.sh

# --- Define Colors ---
red='\e[1;31m'
green='\e[0;32m'
yell='\e[1;33m'
tyblue='\e[1;36m'
BRed='\e[1;31m'
BGreen='\e[1;32m'
BYellow='\e[1;33m'
BBlue='\e[1;34m'
NC='\e[0m'

# --- Colored Output Functions ---
green()    { echo -e "\033[32;1m${*}\033[0m"; }
red()      { echo -e "\033[31;1m${*}\033[0m"; }
yellow()   { echo -e "\033[33;1m${*}\033[0m"; }
tyblue()   { echo -e "\033[36;1m${*}\033[0m"; }
purple()   { echo -e "\033[35;1m${*}\033[0m"; }

# --- fetch_file: unduh + verifikasi (fail-closed) ---
# Dulu `wget <url> && chmod +x && ./script`: kalau 404, wget menulis file
# HTML error, chmod sukses, lalu bash menjalankan HTML itu -> error samar.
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
    if ! bash -n "$tmp" 2>/dev/null; then
        red "Syntax error pada script: $url"; rm -f "$tmp"; return 1
    fi
    mkdir -p "$(dirname "$dest")" || { rm -f "$tmp"; return 1; }
    install -m 755 "$tmp" "$dest" || rc=1
    rm -f "$tmp"
    return $rc
}


cd /root

# --- Virtualization Check ---
# systemd-detect-virt tidak selalu ada (container minimal) -> jangan error.
_virt="$(systemd-detect-virt 2>/dev/null || echo none)"
if [ "$_virt" == "openvz" ]; then
  yellow "OpenVZ is not supported on your dumb server!"
  red "This is for VPS with KVM and VMWare virtualization ONLY!"
  sleep 5
  exit 1
fi

# --- Fix /etc/hosts if Needed ---
localip=$(hostname -I | cut -d' ' -f1)
hst=$(hostname)
dart=$(grep -w "$(hostname)" /etc/hosts | awk '{print $2}')
if [[ "$hst" != "$dart" ]]; then
  echo "$localip $(hostname)" >> /etc/hosts
fi

# --- Create Config Folders ---
mkdir -p /etc/{xray,v2ray}
touch /etc/{xray,v2ray}/{domain,scdomain}

# --- Kernel Headers Check ---
green "[ BENJAMIN ] I thinks that i want to go....."
sleep 0.5
green "[ BENJAMIN ] But i need to check your headers first..."
sleep 0.5
purple "[ INFO ] Checking the headers and getting pawned to hack...."
sleep 0.8

# --- Install Kernel Headers If Needed ---
totet=$(uname -r)
REQUIRED_PKG="linux-headers-$totet"
# BUG LAMA: `dpkg-query ... | grep "ALL DONE NOW it's installed"` tidak pernah
# cocok (dpkg mencetak "install ok installed"), jadi apt-get install selalu
# dijalankan ulang. Pakai `dpkg -s` sebagai penentu.
if ! dpkg -s "$REQUIRED_PKG" >/dev/null 2>&1; then
  echo -e "[ ${BRed}WARNING${NC} ] Trying to install and injected trojan...."
  echo "No $REQUIRED_PKG. Setting up $REQUIRED_PKG."
  apt-get --yes install "$REQUIRED_PKG"
  green "[ BENJAMIN ] If you get error run this shit:"
  echo -e "[ ${BBlue}NOTES${NC} ] apt update && apt upgrade -y && reboot"
  echo -e "[ ${BBlue}NOTES${NC} ] Done? Then run this script again"
  read -rp "Enter to continue..."
else
  echo -e "[ BENJAMIN ] === ALL DONE ==="
fi

# --- Recheck Headers ---
# Dulu: kalau paket header tidak ada, script MENGHAPUS DIRINYA lalu exit.
# Di banyak VPS (OpenVZ/LXC, kernel custom) nama paket header berbeda,
# jadi installer mati sebelum memasang apa pun dan tidak bisa diulang.
# Header hanya dibutuhkan untuk build modul kernel (opsional) -> peringatan saja.
ttet=$(uname -r)
ReqPKG="linux-headers-$ttet"
if ! dpkg -s "$ReqPKG" >/dev/null 2>&1; then
  echo -e "[ ${yell}WARN${NC} ] Paket $ReqPKG tidak tersedia. Dilewati (tidak wajib)."
  echo -e "[ ${yell}WARN${NC} ] Bila perlu modul kernel, pasang manual lalu reboot."
else
  clear
fi

# --- Time Tracking ---
to_human_time() {
  echo "Installation time : $(( ${1} / 3600 )) hours $(( (${1} / 60) % 60 )) minutes $(( ${1} % 60 )) seconds"
}
start=$(date +%s)

# --- Timezone & IPv6 Configuration ---
ln -fs /usr/share/zoneinfo/Asia/Jakarta /etc/localtime
sysctl -w net.ipv6.conf.all.disable_ipv6=1 >/dev/null 2>&1
sysctl -w net.ipv6.conf.default.disable_ipv6=1 >/dev/null 2>&1

# --- Install Dependencies ---
echo -e "[ ${BGreen}INFO${NC} ] Preparing the install file"
# 'python' tidak ada di Debian/Ubuntu modern; pakai python3 (fallback python).
apt install git curl python3 -y >/dev/null 2>&1 || apt install git curl python -y >/dev/null 2>&1
echo -e "[ ${BGreen}INFO${NC} ] Installation file is ready"
sleep 0.5
echo -e "$BGreen Permission Accepted!$NC"
sleep 2

# --- Prepare Domain Setup ---
mkdir -p /var/lib/ >/dev/null 2>&1
# Idempoten: dulu `echo "IP=" >>` menumpuk baris kosong tiap instalasi.
grep -q '^IP=' /var/lib/ipvps.conf 2>/dev/null || echo "IP=" >> /var/lib/ipvps.conf

clear
# Warna
BBlue='\e[1;34m'
BYellow='\e[1;33m'
BGreen='\e[1;32m'
NC='\e[0m' # No Color
Bold='\e[1m'
Reset='\e[0m'
# Icon
star="★"
arrow="➤"
dot="•"
line="──────────────────────────────────────────────────────────────"
# Clear screen
clear
# Header
echo -e "${BBlue}${Bold}"
echo -e "┌───────────────────────────────────────────────────────────────┐"
echo -e "│                       🌐 SETUP DOMAIN VPS                     │"
echo -e "└───────────────────────────────────────────────────────────────┘"
echo -e "${Reset}"
# Options
echo -e "${BYellow}${line}${NC}"
echo -e "${BGreen}${arrow} ${Bold}1.${NC} Gunakan ${Bold}Domain Acak${NC}  ${dot} (Generate domain otomatis)"
echo -e "${BGreen}${arrow} ${Bold}2.${NC} Gunakan ${Bold}Domain Sendiri${NC} ${dot} (Domain milik Lu sendiri!)"
echo -e "${BYellow}${line}${NC}"
# Prompt
read -rp $'\e[1;36m🡺 Pilih opsi [1 / 2] : \e[0m' dns

if [ "$dns" = "1" ]; then
  fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/cf.sh" /root/cf.sh && chmod +x /root/cf.sh && ( cd /root && ./cf.sh )
elif [ "$dns" = "2" ]; then
  read -rp "Enter Your Domain / Masukan Domain : " dom
  # BUG LAMA: dulu `echo "IP=$dom"` menulis DOMAIN ke kolom IP. File ini
  # dibaca sebagai sumber alamat IP oleh menu.sh/usernew.sh/cf.sh, sehingga
  # output akun menampilkan domain di kolom "IP" dan deteksi IP berikutnya
  # ikut salah. Simpan IP publik yang sebenarnya + domain di kunci terpisah.
  _pubip="$(curl -fsSL --connect-timeout 8 --max-time 15 https://ipv4.icanhazip.com 2>/dev/null | tr -d '[:space:]')"
  [ -z "$_pubip" ] && _pubip="$(curl -fsSL --connect-timeout 8 --max-time 15 https://api.ipify.org 2>/dev/null | tr -d '[:space:]')"
  if printf '%s' "$_pubip" | grep -qE '^[0-9]{1,3}(\.[0-9]{1,3}){3}$'; then
    printf 'IP=%s\nDOMAIN=%s\n' "$_pubip" "$dom" > /var/lib/ipvps.conf
  else
    printf 'DOMAIN=%s\n' "$dom" > /var/lib/ipvps.conf
  fi
  for path in /root/scdomain /etc/xray/scdomain /etc/xray/domain /etc/v2ray/domain /root/domain; do
    echo "$dom" > "$path"
  done
else
  red "Input tidak tersedia! 1/2 only!"
  exit 1
fi

# --- Install Scripts ---
green "=== PROCESS INSTALLING ALL SCRIPT ==="
clear

# Warna
BGreen='\e[1;32m'
BYellow='\e[1;33m'
BBlue='\e[1;34m'
BRed='\e[1;31m'
NC='\e[0m' # No Color
Bold='\e[1m'
Reset='\e[0m'
# Emoji & Icon
spark="✨"
gear="⚙️"
rocket="🚀"
dot="•"
line="━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
# Clear screen
clear
# Epic Banner Box
echo -e "${BYellow}${Bold}"
echo -e "╔════════════════════════════════════════════════════╗"
echo -e "║${NC}           ${BGreen}${spark} Installing SSH Websocket ${spark}           ${BYellow}${Bold}║"
echo -e "╚════════════════════════════════════════════════════╝"
echo -e "${NC}"
# Process Display
echo -e "${BBlue}${dot} ${gear} [ BENJAMIN-DEV ] Starting installation process..."
sleep 5
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/ssh-vpn.sh" /root/ssh-vpn.sh && chmod +x /root/ssh-vpn.sh && ( cd /root && ./ssh-vpn.sh )
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/insshws.sh" /root/insshws.sh && chmod +x /root/insshws.sh && ( cd /root && ./insshws.sh )
echo -e "${BBlue}${dot} ${gear} [ BENJAMIN-DEV ] Fetching configuration files..."
sleep 5
echo -e "${BBlue}${dot} ${gear} [ BENJAMIN-DEV ] Enabling services..."
sleep 5
echo -e "${BGreen}${rocket} [ BENJAMIN-DEV ] SSH Websocket Installed Successfully!${NC}"
sleep 0.5
clear

clear
# Warna & Efek
BGreen='\e[1;32m'
BYellow='\e[1;33m'
BBlue='\e[1;34m'
BRed='\e[1;31m'
NC='\e[0m'
Bold='\e[1m'
Dim='\e[2m'
Reset='\e[0m'
# Emoji & Ikon
fire="🔥"
shield="🛡️"
lightning="⚡"
rocket="🚀"
dot="•"
# Clear layar
clear
# Super Banner XRAY
echo -e "${BYellow}${Bold}"
echo -e "╔════════════════════════════════════════════════════╗"
echo -e "║${NC}        ${BGreen}${lightning} ${Bold}XRAY Core Installation Initiated ${lightning}      ${BYellow}${Bold}║"
echo -e "╚════════════════════════════════════════════════════╝"
echo -e "${NC}"
# Proses efek loading (opsional dramatis)
echo -e "${BBlue}${dot} ${shield} Preparing secure transport layer..."
sleep 5
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xray.sh" /root/xray.sh && chmod +x /root/xray.sh && ( cd /root && ./xray.sh )
rm -rf xray.sh
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/ins-xray.sh" /root/ins-xray.sh && chmod +x /root/ins-xray.sh && ( cd /root && ./ins-xray.sh )
echo -e "${BBlue}${dot} ${shield} Deploying XRAY binaries to system path..."
sleep 5
echo -e "${BBlue}${dot} ${shield} Generating configs and TLS templates..."
sleep 5
echo -e "${BGreen}${rocket} XRAY Core Installed Successfully! Enjoy secure tunneling.${NC}"
sleep 2
clear
tyblue "[ BENJAMIN ] === ALL INSTALATION IS COMPLETE, PROCESSING FINISHING THE INSTALATION ==="

# --- Finalization ---
green "[ BENJAMIN ] === FINISHING THE INSTALATION SETUP ==="
cat > /root/.profile << END
if [ "\$BASH" ]; then
  if [ -f ~/.bashrc ]; then
    . ~/.bashrc
  fi
fi
mesg n || true
clear
menu
END
chmod 644 /root/.profile

# --- Clean Logs ---
green "[ BENJAMIN ] === CLEARING LOGS ==="
# BUG LAMA: /root/log-install.txt ikut dihapus di sini, padahal file itu
# sumber data port untuk menu/ssh/usernew.sh & menu/ssh/trial.sh (baris
# "SSH WS" / "SSH SSL WS"). Karena openvpn.sh — satu-satunya penulis blok
# port — tidak dipanggil install-setup.sh, file ini hanya diisi oleh
# insshws.sh. Menghapusnya di sini membuat semua port di output akun kosong.
rm -f /etc/afak.conf
for log in ssh vmess vless trojan shadowsocks; do
  touch "/etc/log-create-${log}.log"
  echo "Log ${log^} Account " > "/etc/log-create-${log}.log"
done

# --- Versioning and Reboot ---
yellow "[ BENJAMIN ]" green "=== STARTED VERSIONING AND REBOOT ==="
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/versi" /opt/.ver || yellow "WARN: versi gagal diunduh, /opt/.ver dibiarkan"
MYIP_TMP="$(curl -fsS --connect-timeout 5 --max-time 15 ipv4.icanhazip.com 2>/dev/null || true)"
if printf '%s' "$MYIP_TMP" | grep -qE '^[0-9]{1,3}(\.[0-9]{1,3}){3}$'; then
    printf '%s\n' "$MYIP_TMP" > /etc/myipvps
else
    yellow "WARN: gagal deteksi IP publik, /etc/myipvps tidak ditulis"
fi

to_human_time "$(( $(date +%s) - ${start} ))"
green "=== ALL DONE! TTD BENJAMINWICKMAN-TOKOMARD-DEV ==="
tyblue "Auto reboot in 10 Seconds"
sleep 10
reboot
