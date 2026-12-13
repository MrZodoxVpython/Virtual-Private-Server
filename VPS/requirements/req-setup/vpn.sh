#!/bin/bash
# =========================================
# Quick Setup | Script Setup Manager
# Edition : Stable Edition 1.0
# Auther  : BENJAMIN-DEV
# (C) Copyright 2025
# =========================================

# initialisasi var
export DEBIAN_FRONTEND=noninteractive
red()  { echo -e "\033[31;1m${*}\033[0m"; }
green(){ echo -e "\033[32;1m${*}\033[0m"; }
OS=`uname -m`;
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
MYIP2="s/xxxxxxxxx/$MYIP/g";
# Dulu: `ip -o $ANU -4 route ...` — $ANU dipakai SEBELUM diisi (kosong),
# lalu `awk '{print $5}'` mengandalkan posisi kolom. Format route berbeda
# antar distro/kernel (mis. tanpa "proto dhcp src"), sehingga $5 bisa bukan
# nama interface -> iptables MASQUERADE di bawah memakai "-o ''" dan NAT
# OpenVPN tidak jalan. Cari kolom setelah kata "dev".
ANU="$(ip -o -4 route show to default 2>/dev/null \
        | awk '{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}')"
if [ -z "$ANU" ]; then
    ANU="$(ls /sys/class/net 2>/dev/null | grep -vE '^(lo|tun|tap|docker|veth|br-)' | head -1)"
fi
if [ -z "$ANU" ]; then
    echo "ERROR: tidak bisa menentukan interface default — NAT OpenVPN tidak akan dibuat." >&2
    exit 1
fi
echo "Interface default: $ANU"

# /root/domain bisa belum ada bila openvpn.sh dijalankan sebelum setup domain.
domain="$(cat /root/domain 2>/dev/null || true)"
if [ -z "$domain" ]; then
    echo "ERROR: /root/domain kosong — jalankan setup domain dulu." >&2
    exit 1
fi

# Install OpenVPN dan Easy-RSA
apt install openvpn easy-rsa unzip -y
apt install openssl iptables iptables-persistent -y

# === Generate PKI sendiri (JANGAN pakai CA dari repo) ===
# CA + server key lama dulu publik di repo → harus dianggap compromised.
EASYRSA_DIR=/etc/openvpn/server/easy-rsa
mkdir -p "$EASYRSA_DIR"
cd "$EASYRSA_DIR" || exit 1

if [ ! -f pki/ca.crt ]; then
    # easy-rsa 3.x: sediakan binary easyrsa di direktori kerja
    if [ ! -x ./easyrsa ]; then
        if command -v make-cadir >/dev/null 2>&1; then
            make-cadir "$EASYRSA_DIR" >/dev/null 2>&1 || true
        fi
        if [ ! -x ./easyrsa ]; then
            for src in /usr/share/easy-rsa/easyrsa /usr/share/easy-rsa/3/easyrsa /usr/share/easy-rsa/3.0/easyrsa; do
                if [ -f "$src" ]; then cp -f "$src" ./easyrsa; break; fi
            done
        fi
    fi
    if [ ! -x ./easyrsa ]; then
        red "[ BENJAMIN ] easy-rsa tidak ditemukan — PKI OpenVPN tidak dibuat."
        red "             Install: apt install easy-rsa"
    else
        cat > vars <<EOF
set_var EASYRSA_ALGO        ec
set_var EASYRSA_CURVE       secp384r1
set_var EASYRSA_CA_EXPIRE   3650
set_var EASYRSA_CERT_EXPIRE 3650
set_var EASYRSA_DN          cn_only
set_var EASYRSA_REQ_CN      Tokomard-OpenVPN-CA
EOF
        ./easyrsa --batch init-pki
        ./easyrsa --batch build-ca nopass
        ./easyrsa --batch build-server-full server nopass
        ./easyrsa --batch gen-dh
        openvpn --genkey secret ta.key
    fi
fi

cd /etc/openvpn/server || exit 1
if [ -f "$EASYRSA_DIR/pki/ca.crt" ]; then
    cp -f "$EASYRSA_DIR/pki/ca.crt"            ca.crt
    cp -f "$EASYRSA_DIR/pki/issued/server.crt" server.crt
    cp -f "$EASYRSA_DIR/pki/private/server.key" server.key
    cp -f "$EASYRSA_DIR/pki/dh.pem"            dh2048.pem
    cp -f "$EASYRSA_DIR/ta.key"                ta.key
    chmod 600 server.key ta.key
    chown -R root:root /etc/openvpn/server/easy-rsa/
else
    red "[ BENJAMIN ] PKI tidak tersedia — OpenVPN tidak akan start tanpa ca/cert/key."
fi

# === Server config (TCP 1194 & UDP 2200) ===
for proto_port in "tcp 1194" "udp 2200"; do
    set -- $proto_port
    cat > "/etc/openvpn/server/server-$1-$2.conf" <<EOF
port $2
proto $1
dev tun
ca ca.crt
cert server.crt
key server.key
dh dh2048.pem
tls-auth ta.key 0
server 10.6.0.0 255.255.255.0
ifconfig-pool-persist ipp.txt
push "redirect-gateway def1 bypass-dhcp"
push "dhcp-option DNS 1.1.1.1"
push "dhcp-option DNS 8.8.8.8"
keepalive 10 120
cipher AES-256-CBC
auth SHA256
user nobody
group nogroup
persist-key
persist-tun
status openvpn-status-$1-$2.log
verb 3
plugin /usr/lib/openvpn/openvpn-plugin-auth-pam.so openvpn
EOF
done

cd
mkdir -p /usr/lib/openvpn/
cp /usr/lib/x86_64-linux-gnu/openvpn/plugins/openvpn-plugin-auth-pam.so /usr/lib/openvpn/openvpn-plugin-auth-pam.so 2>/dev/null || true

# nano /etc/default/openvpn
sed -i 's/#AUTOSTART="all"/AUTOSTART="all"/g' /etc/default/openvpn

# restart openvpn dan cek status openvpn
systemctl enable --now openvpn-server@server-tcp-1194
systemctl enable --now openvpn-server@server-udp-2200
/etc/init.d/openvpn restart
/etc/init.d/openvpn status

# aktifkan ip4 forwarding
echo 1 > /proc/sys/net/ipv4/ip_forward
sed -i 's/#net.ipv4.ip_forward=1/net.ipv4.ip_forward=1/g' /etc/sysctl.conf

# Buat config client TCP 1194
cat > /etc/openvpn/client-tcp-1194.ovpn <<-END
setenv FRIENDLY_NAME "OVPN TCP"
client
dev tun
proto tcp
setenv CLIENT_CERT 0
remote $domain 1194
http-proxy xxxxxxxxx 8000
resolv-retry infinite
route-method exe
nobind
remote-cert-tls server
cipher AES-256-CBC
auth SHA256
persist-key
persist-tun
auth-user-pass
comp-lzo
verb 3
END

sed -i $MYIP2 /etc/openvpn/client-tcp-1194.ovpn;

# Buat config client UDP 2200
cat > /etc/openvpn/client-udp-2200.ovpn <<-END
setenv FRIENDLY_NAME "OVPN UDP"
client
dev tun
proto udp
setenv CLIENT_CERT 0
remote $domain 2200
resolv-retry infinite
route-method exe
nobind
remote-cert-tls server
cipher AES-256-CBC
auth SHA256
persist-key
persist-tun
auth-user-pass
comp-lzo
verb 3
END

sed -i $MYIP2 /etc/openvpn/client-udp-2200.ovpn;

# Buat config client SSL
cat > /etc/openvpn/client-tcp-ssl.ovpn <<-END
setenv FRIENDLY_NAME "OVPN SSL"
client
dev tun
proto tcp
setenv CLIENT_CERT 0
remote $domain 442
resolv-retry infinite
route-method exe
nobind
remote-cert-tls server
cipher AES-256-CBC
auth SHA256
persist-key
persist-tun
auth-user-pass
comp-lzo
verb 3
END

sed -i $MYIP2 /etc/openvpn/client-tcp-ssl.ovpn;

cd
# pada tulisan xxx ganti dengan alamat ip address VPS anda 
/etc/init.d/openvpn restart

# masukkan certificatenya ke dalam config client TCP 1194
echo '<ca>' >> /etc/openvpn/client-tcp-1194.ovpn
cat /etc/openvpn/server/ca.crt >> /etc/openvpn/client-tcp-1194.ovpn
echo '</ca>' >> /etc/openvpn/client-tcp-1194.ovpn

# Copy config OpenVPN client ke home directory root agar mudah didownload ( TCP 1194 )
cp /etc/openvpn/client-tcp-1194.ovpn /home/vps/public_html/client-tcp-1194.ovpn

# masukkan certificatenya ke dalam config client UDP 2200
echo '<ca>' >> /etc/openvpn/client-udp-2200.ovpn
cat /etc/openvpn/server/ca.crt >> /etc/openvpn/client-udp-2200.ovpn
echo '</ca>' >> /etc/openvpn/client-udp-2200.ovpn

# Copy config OpenVPN client ke home directory root agar mudah didownload ( UDP 2200 )
cp /etc/openvpn/client-udp-2200.ovpn /home/vps/public_html/client-udp-2200.ovpn

# masukkan certificatenya ke dalam config client SSL
echo '<ca>' >> /etc/openvpn/client-tcp-ssl.ovpn
cat /etc/openvpn/server/ca.crt >> /etc/openvpn/client-tcp-ssl.ovpn
echo '</ca>' >> /etc/openvpn/client-tcp-ssl.ovpn

# Copy config OpenVPN client ke home directory root agar mudah didownload ( SSL )
cp /etc/openvpn/client-tcp-ssl.ovpn /home/vps/public_html/client-tcp-ssl.ovpn

#firewall untuk memperbolehkan akses UDP dan akses jalur TCP

iptables -t nat -I POSTROUTING -s 10.6.0.0/24 -o $ANU -j MASQUERADE
iptables -t nat -I POSTROUTING -s 10.7.0.0/24 -o $ANU -j MASQUERADE
iptables-save > /etc/iptables.up.rules
chmod +x /etc/iptables.up.rules

iptables-restore -t < /etc/iptables.up.rules
netfilter-persistent save
netfilter-persistent reload

# Restart service openvpn
systemctl enable openvpn
systemctl start openvpn
/etc/init.d/openvpn restart

# Hapus script installer (history TIDAK dihapus — biarkan jejak audit)
rm -f /root/vpn.sh

