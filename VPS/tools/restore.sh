#!/bin/bash

echo "[INFO] Mulai proses restore dari backup..."

BACKUP_DIR="/home/backup-setup"

# Pilih folder backup timestamp (paling baru) atau folder khusus "latest"
# Kalau kamu ingin restore dari backup timestamp tertentu, isi variabel ini
# Contoh: RESTORE_TIMESTAMP="20250518_153045"
RESTORE_TIMESTAMP=""

if [ -z "$RESTORE_TIMESTAMP" ]; then
    echo "[INFO] Restore dari folder backup 'latest'..."
else
    echo "[INFO] Restore dari folder backup dengan timestamp: $RESTORE_TIMESTAMP"
fi

# Fungsi restore file tunggal (cek dulu file backup ada, baru restore)
restore_file() {
    local src="$1"
    local dst="$2"
    if [ -f "$src" ]; then
        echo "Restore $src -> $dst"
        # BUG LAMA: tidak ada mkdir -p. Kalau /etc/nginx belum ada (nginx
        # belum terpasang ulang), cp gagal dan file konfigurasi hilang.
        mkdir -p "$(dirname "$dst")" 2>/dev/null || true
        cp -f "$src" "$dst"
    else
        echo "File backup $src tidak ditemukan, lewati."
    fi
}

# Fungsi restore folder (rekursif)
restore_folder() {
    local src="$1"
    local dst="$2"
    if [ -d "$src" ]; then
        echo "Restore folder $src -> $dst"
        # BUG LAMA: `cp -r "$src" "$dst"` menaruh folder DI DALAM tujuan
        # (mis. /etc/xray/xray) karena $dst sudah ada. Yang benar: salin
        # ISI folder sumber ke folder tujuan.
        mkdir -p "$dst" 2>/dev/null || true
        cp -a "$src/." "$dst/" 2>/dev/null || echo "[WARN] Sebagian isi $src gagal disalin."
    else
        echo "Folder backup $src tidak ditemukan, lewati."
    fi
}

# Tentukan path backup folder untuk restore folder besar
if [ -z "$RESTORE_TIMESTAMP" ]; then
    # Restore dari folder 'latest' (symlink yang ditulis backup.sh)
    etc_xray_src="$BACKUP_DIR/etc_xray-latest"
    etc_v2ray_src="$BACKUP_DIR/etc_v2ray-latest"
    var_log_xray_src="$BACKUP_DIR/var_log_xray-latest"
    home_vps_src="$BACKUP_DIR/home_vps-latest"
    usr_local_bin_src="$BACKUP_DIR/usr_local_bin-latest"
    etc_stunnel_src="$BACKUP_DIR/etc_stunnel-latest"
    systemd_units_src="$BACKUP_DIR/systemd_units-latest"
else
    # Restore dari folder timestamp
    etc_xray_src="$BACKUP_DIR/etc_xray_$RESTORE_TIMESTAMP"
    etc_v2ray_src="$BACKUP_DIR/etc_v2ray_$RESTORE_TIMESTAMP"
    var_log_xray_src="$BACKUP_DIR/var_log_xray_$RESTORE_TIMESTAMP"
    home_vps_src="$BACKUP_DIR/home_vps_$RESTORE_TIMESTAMP"
    usr_local_bin_src="$BACKUP_DIR/usr_local_bin_$RESTORE_TIMESTAMP"
    etc_stunnel_src="$BACKUP_DIR/etc_stunnel_$RESTORE_TIMESTAMP"
    systemd_units_src="$BACKUP_DIR/systemd_units_$RESTORE_TIMESTAMP"
fi

# Restore file-file konfigurasi penting (file tunggal)
restore_file "$BACKUP_DIR/etc_xray/domain.bak" /etc/xray/domain
restore_file "$BACKUP_DIR/etc_xray/scdomain.bak" /etc/xray/scdomain
restore_file "$BACKUP_DIR/etc_v2ray/domain.bak" /etc/v2ray/domain
restore_file "$BACKUP_DIR/etc_v2ray/scdomain.bak" /etc/v2ray/scdomain

restore_file "$BACKUP_DIR/root/domain.bak" /root/domain
restore_file "$BACKUP_DIR/root/scdomain.bak" /root/scdomain
restore_file "$BACKUP_DIR/root/profile.bak" /root/.profile

restore_file "$BACKUP_DIR/var_lib/ipvps.conf.bak" /var/lib/ipvps.conf
restore_file "$BACKUP_DIR/var_lib/sija_ipvps.conf.bak" /var/lib/SIJA/ipvps.conf
restore_file "$BACKUP_DIR/etc/myipvps.bak" /etc/myipvps
restore_file "$BACKUP_DIR/opt/ver.bak" /opt/.ver
restore_file "$BACKUP_DIR/etc/rc.local.bak" /etc/rc.local
restore_file "$BACKUP_DIR/etc/nginx.conf.bak" /etc/nginx/nginx.conf
restore_file "$BACKUP_DIR/etc/iptables.up.rules.bak" /etc/iptables.up.rules

# Restore file log akun (jika ada)
for log in ssh vmess vless trojan shadowsocks; do
    src_log="$BACKUP_DIR/log-create-${log}.log"
    dst_log="/etc/log-create-${log}.log"
    if [ -f "$src_log" ]; then
        echo "Restore $src_log -> $dst_log"
        cp -f "$src_log" "$dst_log"
    else
        echo "File log $src_log tidak ditemukan, lewati."
    fi
done

# Restore folder besar
restore_folder "$etc_xray_src" /etc/xray
restore_folder "$var_log_xray_src" /var/log/xray
restore_folder "$etc_v2ray_src" /etc/v2ray
restore_folder "$home_vps_src" /home/vps
restore_folder "$usr_local_bin_src" /usr/local/bin
restore_folder "$etc_stunnel_src" /etc/stunnel
restore_folder "$systemd_units_src" /etc/systemd/system

# Validasi config Xray setelah restore. Config yang rusak membuat xray
# gagal start, dan itu baru terlihat saat service di-restart.
XRAY_OK=1
if command -v xray >/dev/null 2>&1 && [ -f /etc/xray/config.json ]; then
    if ! xray -test -config /etc/xray/config.json >/dev/null 2>&1; then
        echo "[WARN] /etc/xray/config.json gagal xray -test. Service Xray TIDAK di-restart."
        XRAY_OK=0
    fi
fi

# BUG LAMA: restore selesai tanpa reload/restart. systemd masih memakai unit
# lama (file unit baru saja ditimpa) dan xray/nginx/stunnel masih jalan dengan
# config lama, jadi hasil restore tidak berefek sampai reboot manual.
if [ -d /etc/systemd/system ]; then
    systemctl daemon-reload >/dev/null 2>&1 || true
fi

if [ "$XRAY_OK" = "1" ]; then
    systemctl restart xray >/dev/null 2>&1 || echo "[WARN] Gagal restart xray."
fi
systemctl restart stunnel4 >/dev/null 2>&1 || true
# nginx hanya di-reload bila config-nya lolos uji, supaya nginx tidak mati
# total gara-gara config hasil restore yang rusak.
if command -v nginx >/dev/null 2>&1; then
    if nginx -t >/dev/null 2>&1; then
        systemctl reload nginx >/dev/null 2>&1 || systemctl restart nginx >/dev/null 2>&1 || true
    else
        echo "[WARN] nginx -t gagal, nginx tidak di-reload."
    fi
fi
systemctl restart ws-dropbear >/dev/null 2>&1 || true
systemctl restart ws-stunnel >/dev/null 2>&1 || true

echo "[INFO] Restore selesai."
