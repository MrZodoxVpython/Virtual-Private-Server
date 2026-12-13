#!/bin/bash

echo "[UNINSTALL] Menghapus semua file, folder, dan service yang dibuat oleh setup.sh dan semua dependensinya..."

# === 1. Hentikan dan Nonaktifkan Service ===
echo "[UNINSTALL] Menonaktifkan dan menghentikan service terkait..."
SERVICES=(
  xray.service
  runn
  ws-dropbear.service
  ws-stunnel.service
  rc-local
  stunnel4
  nginx
)

for svc in "${SERVICES[@]}"; do
  systemctl disable $svc >/dev/null 2>&1
  systemctl stop $svc >/dev/null 2>&1
done

# === 2. Hapus systemd service unit ===
echo "[UNINSTALL] Menghapus unit systemd..."
rm -f /etc/systemd/system/{xray.service,runn.service,ws-dropbear.service,ws-stunnel.service,rc-local.service}
rm -f /etc/systemd/system/nginx.service.d/override.conf
systemctl daemon-reload

# === 3. Hapus konfigurasi, folder, dan file penting ===
echo "[UNINSTALL] Menghapus file konfigurasi dan sistem..."
rm -rf /etc/xray /etc/v2ray /var/log/xray /usr/local/bin/ws-* /usr/local/bin/xray
rm -rf /etc/stunnel /etc/default/dropbear /etc/rc.local /etc/issue.net
rm -rf /etc/nginx/conf.d/xray.conf /etc/nginx/sites-available/default /etc/nginx/sites-enabled/default
rm -rf /usr/local/ddos /usr/local/bin/ssl_renew.sh /root/.acme.sh
# JANGAN `rm -rf /opt` — banyak paket pihak ketiga (mis. Google Chrome,
# monitoring agent) memasang dirinya di /opt. Hanya hapus artefak kita.
rm -f /opt/.ver
rm -rf /var/lib/ipvps.conf /var/lib/SIJA /etc/myipvps
# /root/.profile JANGAN dihapus total — itu milik sistem. Kembalikan ke default.
rm -rf /home/vps /home/re_otm /root/domain /root/scdomain /root/log-install.txt
if [ -f /root/.profile ] && grep -q '^menu$' /root/.profile 2>/dev/null; then
    cat > /root/.profile <<'PROFILE'
# ~/.profile: executed by Bourne-compatible login shells.

if [ "$BASH" ]; then
  if [ -f ~/.bashrc ]; then
    . ~/.bashrc
  fi
fi

mesg n 2> /dev/null || true
PROFILE
    chmod 644 /root/.profile
fi

# === 4. Hapus sisa file script yang diunduh oleh setup.sh ===
echo "[UNINSTALL] Menghapus script hasil download setup..."
rm -f /root/{cf.sh,ssh-vpn.sh,ins-xray.sh,insshws.sh,key.pem,cert.pem,bbr.sh}

# === 5. Hapus script handler/menu tools ===
echo "[UNINSTALL] Menghapus semua script menu dan handler dari /usr/bin/..."
# Dulu: `rm -f /usr/bin/*.sh /usr/bin/*.py` -> ikut menghapus file SISTEM
# seperti /usr/bin/gettext.sh dan socat-*.sh. Sekarang allowlist eksplisit.
VPN_BINS=(
  menu xp running tendang ceklim cek member delete hapus renew trial
  usernew user-lock user-unlock autokill bw add-host auto-reboot
  certv2ray m-dns m-domain m-system restart sshws tcp xpnotnormal
  add-ws del-ws renew-ws cek-ws trialvmess
  add-vless del-vless renew-vless cek-vless trialvless
  add-tr del-tr renew-tr cek-tr trialtrojan
  add-ssws del-ssws renew-ssws cek-ssws trialssws
  m-ssws m-trojan m-vless m-vmess m-sshovpn
  webadmin xolpanel
)
for b in "${VPN_BINS[@]}"; do
  rm -f "/usr/bin/$b"
done

# === 6. Bersihkan cron job otomatis ===
echo "[UNINSTALL] Menghapus cron jobs..."
rm -f /etc/cron.d/re_otm /etc/cron.d/xp_otm

# === 7. Flush dan simpan ulang aturan iptables ===
echo "[UNINSTALL] Membersihkan aturan firewall iptables..."
# Set policy ACCEPT dulu supaya `iptables -F` tidak meninggalkan
# policy DROP yang membuat VPS tidak bisa diakses setelah reboot.
iptables -P INPUT ACCEPT 2>/dev/null || true
iptables -P FORWARD ACCEPT 2>/dev/null || true
iptables -P OUTPUT ACCEPT 2>/dev/null || true
iptables -F
iptables -X
iptables-save > /etc/iptables.up.rules
netfilter-persistent save
netfilter-persistent reload

echo ""
echo ""
echo "[UNINSTALL] Proses uninstall selesai."
read -rp "Reboot sekarang? [y/N]: " _yn
case "$_yn" in
    [Yy]*) echo "[UNINSTALL] Reboot dalam 5 detik... (Ctrl+C untuk batal)"; sleep 5; reboot ;;
    *)     echo "[UNINSTALL] Reboot dilewati. Jalankan 'reboot' manual bila perlu." ;;
esac
