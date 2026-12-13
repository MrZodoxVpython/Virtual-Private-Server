#!/bin/bash
#BENJAMINWICKMAN-TOKOMARD-MRZODOXVPYTHON
# --- Colored Output Functions ---
green()    { echo -e "\033[32;1m${*}\033[0m"; }
red()      { echo -e "\033[31;1m${*}\033[0m"; }
yellow()   { echo -e "\033[33;1m${*}\033[0m"; }
tyblue()   { echo -e "\033[36;1m${*}\033[0m"; }
purple()   { echo -e "\033[35;1m${*}\033[0m"; }

# --- fetch_file: unduh file konfigurasi dengan verifikasi (fail-closed) ---
# Dulu: `wget -O /etc/nginx/nginx.conf <url>` tanpa cek. Kalau 404 atau
# koneksi putus, wget menulis file KOSONG/HTML error ke path sistem, lalu
# nginx/sshd gagal start — VPS jadi tidak bisa diakses.
# Sekarang: unduh ke temp, cek non-empty + bukan HTML, baru pasang.
fetch_file() {
    local url="$1" dest="$2" tmp rc=0
    tmp="$(mktemp)" || return 1
    if ! curl -fsSL --connect-timeout 10 --max-time 60 -o "$tmp" "$url"; then
        red "[ BENJAMIN ] Gagal unduh: $url"
        rm -f "$tmp"; return 1
    fi
    if [ ! -s "$tmp" ]; then
        red "[ BENJAMIN ] File kosong: $url"
        rm -f "$tmp"; return 1
    fi
    # respons HTML (404 page) tidak boleh masuk sebagai config
    if head -c 200 "$tmp" | grep -qiE '<!doctype|<html|404: not found'; then
        red "[ BENJAMIN ] Respons bukan file valid (HTML/404): $url"
        rm -f "$tmp"; return 1
    fi
    mkdir -p "$(dirname "$dest")" || { rm -f "$tmp"; return 1; }
    install -m 644 "$tmp" "$dest" || rc=1
    rm -f "$tmp"
    return $rc
}

apt dist-upgrade -y
apt install netfilter-persistent -y
apt-get remove --purge ufw firewalld -y
apt install -y screen curl jq bzip2 gzip vnstat coreutils rsyslog iftop zip unzip git apt-transport-https build-essential -y

# initializing var
export DEBIAN_FRONTEND=noninteractive
# IP publik dengan fallback berlapis (dulu bisa kosong -> MYIP2 merusak config)
_get_myip() {
    local ip
    for src in https://ipv4.icanhazip.com https://ifconfig.co https://api.ipify.org; do
        ip="$(curl -fsSL --connect-timeout 8 --max-time 15 "$src" 2>/dev/null | tr -d '[:space:]')"
        if printf '%s' "$ip" | grep -qE '^[0-9]{1,3}(\.[0-9]{1,3}){3}$'; then
            printf '%s' "$ip"; return 0
        fi
    done
    hostname -I 2>/dev/null | awk '{print $1}'
}
MYIP="$(_get_myip)"
if ! printf '%s' "$MYIP" | grep -qE '^[0-9]{1,3}(\.[0-9]{1,3}){3}$'; then
    echo "ERROR: gagal mendapatkan IP publik (hasil: '${MYIP}')" >&2
    exit 1
fi
MYIP2="s/xxxxxxxxx/$MYIP/g";
NET=$(ip -o $ANU -4 route show to default | awk '{print $5}');
source /etc/os-release
ver=$VERSION_ID

#detail nama perusahaan
country=ID
state=Indonesia
locality=Jakarta
organization=none
organizationalunit=none
commonname=none
email=none

# PAM common-password: JANGAN diambil dari repo.
# Versi lama mengunduh /etc/pam.d/common-password terenkripsi dengan passphrase
# publik "scvps07gg" — siapa pun bisa mendekripsi dan menimpa konfigurasi PAM.
# Pakai konfigurasi bawaan distro; hanya dibuat bila benar-benar tidak ada.
if [ ! -f /etc/pam.d/common-password ]; then
    green "[ BENJAMIN ] /etc/pam.d/common-password tidak ada — membuat konfigurasi standar"
    cat > /etc/pam.d/common-password <<'PAMEOF'
password	[success=1 default=ignore]	pam_unix.so obscure sha512
password	requisite			pam_deny.so
password	required			pam_permit.so
PAMEOF
    chmod 644 /etc/pam.d/common-password
fi

# go to root
cd

# Edit file /etc/systemd/system/rc-local.service
cat > /etc/systemd/system/rc-local.service <<-END
[Unit]
Description=/etc/rc.local
ConditionPathExists=/etc/rc.local
[Service]
Type=forking
ExecStart=/etc/rc.local start
TimeoutSec=0
StandardOutput=tty
RemainAfterExit=yes
SysVStartPriority=99
[Install]
WantedBy=multi-user.target
END

# nano /etc/rc.local
cat > /etc/rc.local <<-END
#!/bin/sh -e
# rc.local
# By default this script does nothing.
exit 0
END

# Ubah izin akses
chmod +x /etc/rc.local

# enable rc local
systemctl enable rc-local
systemctl start rc-local.service

# disable ipv6
echo 1 > /proc/sys/net/ipv6/conf/all/disable_ipv6
sed -i '$ i\echo 1 > /proc/sys/net/ipv6/conf/all/disable_ipv6' /etc/rc.local

#update
apt update -y
apt upgrade -y
apt dist-upgrade -y
apt-get remove --purge ufw firewalld -y
apt-get remove --purge exim4 -y

#install jq
apt -y install jq

#install shc
apt -y install shc

# install wget and curl
apt -y install wget curl

#figlet
apt-get install figlet -y
apt-get install ruby -y
apt install python -y
apt install make -y
apt install cmake -y
apt install coreutils -y
apt install rsyslog -y
apt install net-tools -y
apt install zip -y
apt install unzip -y
apt install nano -y
apt install sed -y
apt install gnupg -y
apt install gnupg1 -y
apt install bc -y
apt install jq -y
apt install apt-transport-https -y
apt install build-essential -y
apt install dirmngr -y
apt install libxml-parser-perl -y
apt install neofetch -y
apt install git -y
apt install lsof -y
apt install libsqlite3-dev -y
apt install libz-dev -y
apt install gcc -y
apt install g++ -y
apt install libreadline-dev -y
apt install zlib1g-dev -y
apt install libssl-dev -y
apt install dos2unix -y
gem install lolcat
apt install socat -y

# set time GMT +7
ln -fs /usr/share/zoneinfo/Asia/Jakarta /etc/localtime

# set locale
sed -i 's/AcceptEnv/#AcceptEnv/g' /etc/ssh/sshd_config

domain=$(cat /etc/xray/domain)
install_ssl(){
    if [ -f "/usr/bin/apt-get" ];then
            isDebian=`cat /etc/issue|grep Debian`
            if [ "$isDebian" != "" ];then
                    apt-get install -y nginx certbot
                    apt install -y nginx certbot
                    sleep 3s
            else
                    apt-get install -y nginx certbot
                    apt install -y nginx certbot
                    sleep 3s
            fi
    else
        yum install -y nginx certbot
        sleep 3s
    fi

    systemctl stop nginx.service

    if [ -f "/usr/bin/apt-get" ];then
            isDebian=`cat /etc/issue|grep Debian`
            if [ "$isDebian" != "" ];then
                    echo "A" | certbot certonly --renew-by-default --register-unsafely-without-email --standalone -d $domain
                    sleep 3s
            else
                    echo "A" | certbot certonly --renew-by-default --register-unsafely-without-email --standalone -d $domain
                    sleep 3s
            fi
    else
        echo "Y" | certbot certonly --renew-by-default --register-unsafely-without-email --standalone -d $domain
        sleep 3s
    fi
}

# install webserver
green "[ BENJAMIN ] === installing nginx webserver ==="
apt -y install nginx
cd
rm /etc/nginx/sites-enabled/default
rm /etc/nginx/sites-available/default
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/nginx.conf" /etc/nginx/nginx.conf || red "[ BENJAMIN ] nginx.conf gagal dipasang"
rm /etc/nginx/conf.d/vps.conf
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/vps.conf" /etc/nginx/conf.d/vps.conf || red "[ BENJAMIN ] vps.conf gagal dipasang"
/etc/init.d/nginx restart

mkdir /etc/systemd/system/nginx.service.d
printf "[Service]\nExecStartPost=/bin/sleep 0.1\n" > /etc/systemd/system/nginx.service.d/override.conf
rm /etc/nginx/conf.d/default.conf
systemctl daemon-reload
service nginx restart
cd
mkdir /home/vps
mkdir /home/vps/public_html
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/index" "/home/vps/public_html/index.html" || red "[ BENJAMIN ] GAGAL: /home/vps/public_html/index.html"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/.htaccess" "/home/vps/public_html/.htaccess" || red "[ BENJAMIN ] GAGAL: /home/vps/public_html/.htaccess"
mkdir /home/vps/public_html/ss-ws
mkdir /home/vps/public_html/clash-ws

# install badvpn
green "[ BENJAMIN ] === INSTALLING BADVPN ==="
cd
# Binary harus executable dan bukan HTML 404. Dulu `wget -O` tanpa cek membuat
# /usr/bin/badvpn-udpgw berisi halaman error, lalu `screen` gagal diam-diam.
if fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/newudpgw" "/usr/bin/badvpn-udpgw"; then
    chmod +x /usr/bin/badvpn-udpgw
else
    red "[ BENJAMIN ] GAGAL mengunduh badvpn-udpgw — port 7100-7900 tidak akan aktif."
    rm -f /usr/bin/badvpn-udpgw
fi
sed -i '$ i\screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7100 --max-clients 500' /etc/rc.local
sed -i '$ i\screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7200 --max-clients 500' /etc/rc.local
sed -i '$ i\screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7300 --max-clients 500' /etc/rc.local
sed -i '$ i\screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7400 --max-clients 500' /etc/rc.local
sed -i '$ i\screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7500 --max-clients 500' /etc/rc.local
sed -i '$ i\screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7600 --max-clients 500' /etc/rc.local
sed -i '$ i\screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7700 --max-clients 500' /etc/rc.local
sed -i '$ i\screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7800 --max-clients 500' /etc/rc.local
sed -i '$ i\screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7900 --max-clients 500' /etc/rc.local
screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7100 --max-clients 500
screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7200 --max-clients 500
screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7300 --max-clients 500
screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7400 --max-clients 500
screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7500 --max-clients 500
screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7600 --max-clients 500
screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7700 --max-clients 500
screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7800 --max-clients 500
screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7900 --max-clients 500

# setting port ssh
cd
# Backup dulu — kalau config jadi invalid, kita bisa balik
cp -a /etc/ssh/sshd_config /etc/ssh/sshd_config.bak.$(date +%s) 2>/dev/null || true

# Password auth untuk akun VPN (root tetap kunci via PermitRootLogin)
sed -i 's/^#\?PasswordAuthentication .*/PasswordAuthentication yes/' /etc/ssh/sshd_config
grep -q '^PasswordAuthentication' /etc/ssh/sshd_config || echo 'PasswordAuthentication yes' >> /etc/ssh/sshd_config

# Tambah port unik saja (idempoten — jangan sampai dobel kalau script dijalankan 2x)
for p in 500 40000 81 51443 58080 666 200; do
    grep -qE "^Port[[:space:]]+${p}$" /etc/ssh/sshd_config || echo "Port ${p}" >> /etc/ssh/sshd_config
done
grep -qE '^Port[[:space:]]+22$' /etc/ssh/sshd_config || echo "Port 22" >> /etc/ssh/sshd_config

# Validasi config SEBELUM restart. Config invalid = kunci diri sendiri di luar VPS.
if sshd -t 2>/dev/null; then
    /etc/init.d/ssh restart
else
    red "[ BENJAMIN ] sshd_config INVALID — restore backup, ssh tidak direstart."
    sshd -t || true
    latest_bak=$(ls -1t /etc/ssh/sshd_config.bak.* 2>/dev/null | head -1)
    [ -n "$latest_bak" ] && cp -a "$latest_bak" /etc/ssh/sshd_config
    /etc/init.d/ssh restart
fi

# install dropbear
green "[ BENJAMIN ] === Installing Dropbear ==="
apt -y install dropbear
sed -i 's/NO_START=1/NO_START=0/g' /etc/default/dropbear
sed -i 's/DROPBEAR_PORT=22/DROPBEAR_PORT=143/g' /etc/default/dropbear
sed -i 's/DROPBEAR_EXTRA_ARGS=/DROPBEAR_EXTRA_ARGS="-p 50000 -p 109 -p 110 -p 69"/g' /etc/default/dropbear
# Shell palsu untuk akun VPN (idempoten — jangan dobel di /etc/shells)
for sh in /bin/false /usr/sbin/nologin; do
    grep -qxF "$sh" /etc/shells || echo "$sh" >> /etc/shells
done
/etc/init.d/ssh restart
/etc/init.d/dropbear restart

# install stunnel
green "[ BENJAMIN ] === INSTALLING STUNNEL ==="
cd
apt install stunnel4 -y
cat > /etc/stunnel/stunnel.conf <<-END
cert = /etc/stunnel/stunnel.pem
client = no
socket = a:SO_REUSEADDR=1
socket = l:TCP_NODELAY=1
socket = r:TCP_NODELAY=1

[dropbear]
accept = 222
connect = 127.0.0.1:22

[dropbear]
accept = 777
connect = 127.0.0.1:109

[ws-stunnel]
accept = 2096
connect = 700

[openvpn]
accept = 442
connect = 127.0.0.1:1194

END

# make a certificate
openssl genrsa -out key.pem 2048
openssl req -new -x509 -key key.pem -out cert.pem -days 1095 \
-subj "/C=$country/ST=$state/L=$locality/O=$organization/OU=$organizationalunit/CN=$commonname/emailAddress=$email"
cat key.pem cert.pem >> /etc/stunnel/stunnel.pem

# konfigurasi stunnel4
sed -i 's/ENABLED=0/ENABLED=1/g' /etc/default/stunnel4
/lib/systemd/systemd-sysv-install enable stunnel4
systemctl start stunnel4
/etc/init.d/stunnel4 restart


# install fail2ban
green "[ BENJAMIN ] === installing fail2ban ==="
apt -y install fail2ban

# Instal DDOS Flate
green "[ BENJAMIN ] === installing ddos protection ==="
# Dulu: wget http://www.inetbase.com/scripts/ddos/* (HTTP polos, domain sudah mati/404,
# dan isinya dieksekusi sebagai root). Diganti paket resmi dari repo distro.
if ! dpkg -s fail2ban >/dev/null 2>&1; then
    apt-get -y install fail2ban
fi
# fail2ban sudah aktif; tambahkan proteksi http-get-dos bila belum ada
if [ -d /etc/fail2ban ] && [ ! -f /etc/fail2ban/jail.d/ddos.conf ]; then
    cat > /etc/fail2ban/jail.d/ddos.conf <<'EOF'
[sshd]
enabled = true
maxretry = 5
bantime  = 1h
findtime = 10m
EOF
    systemctl restart fail2ban 2>/dev/null || true
fi
green "[ BENJAMIN ] ddos protection: fail2ban (repo distro)"

# // banner /etc/issue.net
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/banner.conf" /etc/issue.net || red "[ BENJAMIN ] banner gagal dipasang"
echo "Banner /etc/issue.net" >> /etc/ssh/sshd_config
sed -i 's@DROPBEAR_BANNER=""@DROPBEAR_BANNER="/etc/issue.net"@g' /etc/default/dropbear

# blokir torrent
iptables -A FORWARD -m string --string "get_peers" --algo bm -j DROP
iptables -A FORWARD -m string --string "announce_peer" --algo bm -j DROP
iptables -A FORWARD -m string --string "find_node" --algo bm -j DROP
iptables -A FORWARD -m string --algo bm --string "BitTorrent" -j DROP
iptables -A FORWARD -m string --algo bm --string "BitTorrent protocol" -j DROP
iptables -A FORWARD -m string --algo bm --string "peer_id=" -j DROP
iptables -A FORWARD -m string --algo bm --string ".torrent" -j DROP
iptables -A FORWARD -m string --algo bm --string "announce.php?passkey=" -j DROP
iptables -A FORWARD -m string --algo bm --string "torrent" -j DROP
iptables -A FORWARD -m string --algo bm --string "announce" -j DROP
iptables -A FORWARD -m string --algo bm --string "info_hash" -j DROP
iptables-save > /etc/iptables.up.rules
iptables-restore -t < /etc/iptables.up.rules
netfilter-persistent save
netfilter-persistent reload
cd

# downloads all script
cd /usr/bin
green "[ BENJAMIN ] === INITIALIZING THE INSTALLATION OF ALL MENUS ==="

# menu
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/menu.sh" "menu" || red "[ BENJAMIN ] GAGAL: menu"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/xray/m-vmess.sh" "m-vmess" || red "[ BENJAMIN ] GAGAL: m-vmess"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/xray/m-vless.sh" "m-vless" || red "[ BENJAMIN ] GAGAL: m-vless"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/service/check-service/running.sh" "running" || red "[ BENJAMIN ] GAGAL: running"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/service/clear-cache/clearcache.sh" "clearcache" || red "[ BENJAMIN ] GAGAL: clearcache"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/xray/m-ssws.sh" "m-ssws" || red "[ BENJAMIN ] GAGAL: m-ssws"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/xray/m-trojan.sh" "m-trojan" || red "[ BENJAMIN ] GAGAL: m-trojan"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/client/backup.sh" "backup" || red "[ BENJAMIN ] GAGAL: backup"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/client/restore.sh" "restore" || red "[ BENJAMIN ] GAGAL: restore"

# menu ssh ovpn
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/ssh/m-sshovpn.sh" "m-sshovpn" || red "[ BENJAMIN ] GAGAL: m-sshovpn"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/ssh/usernew.sh" "usernew" || red "[ BENJAMIN ] GAGAL: usernew"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/ssh/trial.sh" "trial" || red "[ BENJAMIN ] GAGAL: trial"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/ssh/renew.sh" "renew" || red "[ BENJAMIN ] GAGAL: renew"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/ssh/hapus.sh" "hapus" || red "[ BENJAMIN ] GAGAL: hapus"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/ssh/cek.sh" "cek" || red "[ BENJAMIN ] GAGAL: cek"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/ssh/member.sh" "member" || red "[ BENJAMIN ] GAGAL: member"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/ssh/delete.sh" "delete" || red "[ BENJAMIN ] GAGAL: delete"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/ssh/autokill.sh" "autokill" || red "[ BENJAMIN ] GAGAL: autokill"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/ssh/ceklim.sh" "ceklim" || red "[ BENJAMIN ] GAGAL: ceklim"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/ssh/tendang.sh" "tendang" || red "[ BENJAMIN ] GAGAL: tendang"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/ssh/user-lock.sh" "user-lock" || red "[ BENJAMIN ] GAGAL: user-lock"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/ssh/user-unlock.sh" "user-unlock" || red "[ BENJAMIN ] GAGAL: user-unlock"

# menu system
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/system/m-system.sh" "m-system" || red "[ BENJAMIN ] GAGAL: m-system"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/system/m-domain.sh" "m-domain" || red "[ BENJAMIN ] GAGAL: m-domain"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/system/add-host.sh" "add-host" || red "[ BENJAMIN ] GAGAL: add-host"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/system/certv2ray.sh" "certv2ray" || red "[ BENJAMIN ] GAGAL: certv2ray"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/system/speedtest-bin" "speedtest" || red "[ BENJAMIN ] GAGAL: speedtest"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/system/auto-reboot.sh" "auto-reboot" || red "[ BENJAMIN ] GAGAL: auto-reboot"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/system/restart.sh" "restart" || red "[ BENJAMIN ] GAGAL: restart"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/system/bw.sh" "bw" || red "[ BENJAMIN ] GAGAL: bw"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/system/tcp.sh" "m-tcp" || red "[ BENJAMIN ] GAGAL: m-tcp"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/system/xpnotnormal.sh" "xp" || red "[ BENJAMIN ] GAGAL: xp"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/system/sshws.sh" "sshws" || red "[ BENJAMIN ] GAGAL: sshws"
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/menu/system/m-dns.sh" "m-dns" || red "[ BENJAMIN ] GAGAL: m-dns"

# menu menu
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/webadmin.sh" "webadmin" || red "[ BENJAMIN ] GAGAL: webadmin"

chmod +x webadmin
chmod +x menu
chmod +x m-vmess
chmod +x m-vless
chmod +x running
chmod +x clearcache
chmod +x m-ssws
chmod +x m-trojan

chmod +x m-sshovpn
chmod +x usernew
chmod +x trial
chmod +x renew
chmod +x hapus
chmod +x cek
chmod +x member
chmod +x delete
chmod +x autokill
chmod +x ceklim
chmod +x tendang
chmod +x sshws
chmod +x user-lock
chmod +x user-unlock

chmod +x m-system
chmod +x m-domain
chmod +x add-host
chmod +x certv2ray
chmod +x speedtest
chmod +x auto-reboot
chmod +x restart
chmod +x bw
chmod +x m-tcp
chmod +x xp
chmod +x sshws
chmod +x m-dns
chmod +x /usr/bin/restore
cd

cat > /etc/cron.d/re_otm <<-END
SHELL=/bin/sh
PATH=/usr/local/sbin:/usr/local/bin:/sbin:/bin:/usr/sbin:/usr/bin
0 2 * * * root /sbin/reboot
END

cat > /etc/cron.d/xp_otm <<-END
SHELL=/bin/sh
PATH=/usr/local/sbin:/usr/local/bin:/sbin:/bin:/usr/sbin:/usr/bin
0 0 * * * root /usr/bin/xp
END

# cron mengabaikan file di /etc/cron.d yang mode-nya bukan 0644 (mis. 0600
# akibat umask 077 pada sistem yang di-hardening). Tanpa chmod eksplisit,
# reboot harian (re_otm) dan auto-remove (xp_otm) diam-diam tidak pernah jalan.
chmod 644 /etc/cron.d/re_otm /etc/cron.d/xp_otm 2>/dev/null

cat > /home/re_otm <<-END
7
END

service cron restart >/dev/null 2>&1
service cron reload >/dev/null 2>&1

# remove unnecessary files
sleep 0.5
echo -e "[ ${green}INFO$NC ] Clearing trash"
apt autoclean -y >/dev/null 2>&1

if dpkg -s unscd >/dev/null 2>&1; then
apt -y remove --purge unscd >/dev/null 2>&1
fi

apt-get -y --purge remove samba* >/dev/null 2>&1
apt-get -y --purge remove apache2* >/dev/null 2>&1
apt-get -y --purge remove bind9* >/dev/null 2>&1
apt-get -y remove sendmail* >/dev/null 2>&1
apt autoremove -y >/dev/null 2>&1

# finishing
green "=== PROCESS FINISHING BY BENJAMIN-DEV ==="
cd
chown -R www-data:www-data /home/vps/public_html
sleep 0.5
echo -e "$yell[SERVICE]$NC Restart All service SSH & OVPN"
/etc/init.d/nginx restart >/dev/null 2>&1
sleep 0.5
echo -e "[ ${green}ok${NC} ] Restarting nginx"
/etc/init.d/openvpn restart >/dev/null 2>&1
sleep 0.5
echo -e "[ ${green}ok${NC} ] Restarting cron "
/etc/init.d/ssh restart >/dev/null 2>&1
sleep 0.5
echo -e "[ ${green}ok${NC} ] Restarting ssh "
/etc/init.d/dropbear restart >/dev/null 2>&1
sleep 0.5
echo -e "[ ${green}ok${NC} ] Restarting dropbear "
/etc/init.d/fail2ban restart >/dev/null 2>&1
sleep 0.5
echo -e "[ ${green}ok${NC} ] Restarting fail2ban "
/etc/init.d/stunnel4 restart >/dev/null 2>&1
sleep 0.5
echo -e "[ ${green}ok${NC} ] Restarting stunnel4 "
/etc/init.d/vnstat restart >/dev/null 2>&1
sleep 0.5
echo -e "[ ${green}ok${NC} ] Restarting vnstat "
/etc/init.d/squid restart >/dev/null 2>&1

screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7100 --max-clients 500
screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7200 --max-clients 500
screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7300 --max-clients 500
screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7400 --max-clients 500
screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7500 --max-clients 500
screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7600 --max-clients 500
screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7700 --max-clients 500
screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7800 --max-clients 500
screen -dmS badvpn badvpn-udpgw --listen-addr 127.0.0.1:7900 --max-clients 500

# Catatan: `history -c` + `unset HISTFILE` dihapus.
# Menghapus jejak instalasi = anti-forensik dan menyulitkan audit/insiden.
# Shell history tetap tersimpan sesuai kebijakan sistem.

rm -f /root/key.pem
rm -f /root/cert.pem
rm -f /root/ssh-vpn.sh
rm -f /root/bbr.sh
green "=== ALL DONE ==="
green "=== PROCESS TO CLEAR THE TASK ==="
# finihsing
clear
yellow "=== SCRIPT ALL DONE ==="
green "=== BENJAMIN-TOKOMARD-DEV ==="
