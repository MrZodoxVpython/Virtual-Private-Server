#!/bin/bash

echo "[INFO] Membuat backup sebelum perubahan..."

# Buat folder backup utama
BACKUP_DIR="/home/backup-setup"
mkdir -p "$BACKUP_DIR"

# Folder target backup
mkdir -p "$BACKUP_DIR"/{etc_xray,etc_v2ray,root,var_lib,etc,opt}

# Backup file-file konfigurasi penting
[ -f /etc/xray/domain ] && cp /etc/xray/domain "$BACKUP_DIR/etc_xray/domain.bak"
[ -f /etc/xray/scdomain ] && cp /etc/xray/scdomain "$BACKUP_DIR/etc_xray/scdomain.bak"
[ -f /etc/v2ray/domain ] && cp /etc/v2ray/domain "$BACKUP_DIR/etc_v2ray/domain.bak"
[ -f /etc/v2ray/scdomain ] && cp /etc/v2ray/scdomain "$BACKUP_DIR/etc_v2ray/scdomain.bak"

# Backup file di /root
[ -f /root/domain ] && cp /root/domain "$BACKUP_DIR/root/domain.bak"
[ -f /root/scdomain ] && cp /root/scdomain "$BACKUP_DIR/root/scdomain.bak"
[ -f /root/.profile ] && cp /root/.profile "$BACKUP_DIR/root/profile.bak"

# Backup file di /var/lib dan /etc
[ -f /var/lib/ipvps.conf ] && cp /var/lib/ipvps.conf "$BACKUP_DIR/var_lib/ipvps.conf.bak"
[ -f /var/lib/SIJA/ipvps.conf ] && cp /var/lib/SIJA/ipvps.conf "$BACKUP_DIR/var_lib/sija_ipvps.conf.bak"
[ -f /etc/myipvps ] && cp /etc/myipvps "$BACKUP_DIR/etc/myipvps.bak"
# BUG LAMA: ditulis ke $BACKUP_DIR/opt-ver.bak, padahal restore.sh membaca
# $BACKUP_DIR/opt/ver.bak. Akibatnya /opt/.ver tidak pernah kembali.
[ -f /opt/.ver ] && cp /opt/.ver "$BACKUP_DIR/opt/ver.bak"
# BUG LAMA: rc.local.bak / nginx.conf.bak / iptables.up.rules.bak ditulis
# langsung di root backup, sedangkan restore.sh membacanya dari subfolder
# etc/. Semua file ini tidak pernah ter-restore.
[ -f /etc/rc.local ] && cp /etc/rc.local "$BACKUP_DIR/etc/rc.local.bak"
[ -f /etc/nginx/nginx.conf ] && cp /etc/nginx/nginx.conf "$BACKUP_DIR/etc/nginx.conf.bak"
[ -f /etc/iptables.up.rules ] && cp /etc/iptables.up.rules "$BACKUP_DIR/etc/iptables.up.rules.bak"

# Backup file log akun jika ada
for log in ssh vmess vless trojan shadowsocks; do
    [ -f "/etc/log-create-${log}.log" ] && cp "/etc/log-create-${log}.log" "$BACKUP_DIR/"
done

# Backup folder-folder besar (dengan timestamp agar unik)
timestamp=$(date +%s)
cp -r /etc/xray "$BACKUP_DIR/etc_xray_$timestamp" 2>/dev/null
cp -r /var/log/xray "$BACKUP_DIR/var_log_xray_$timestamp" 2>/dev/null
cp -r /etc/v2ray "$BACKUP_DIR/etc_v2ray_$timestamp" 2>/dev/null
cp -r /home/vps "$BACKUP_DIR/home_vps_$timestamp" 2>/dev/null
cp -r /usr/local/bin "$BACKUP_DIR/usr_local_bin_$timestamp" 2>/dev/null
cp -r /etc/stunnel "$BACKUP_DIR/etc_stunnel_$timestamp" 2>/dev/null
cp -r /etc/systemd/system "$BACKUP_DIR/systemd_units_$timestamp" 2>/dev/null

# Retensi: tiap pemanggilan menyalin direktori besar. Tanpa pembersihan,
# disk VPS kecil penuh perlahan. Simpan 5 salinan terbaru per kategori.
for prefix in etc_xray var_log_xray etc_v2ray home_vps usr_local_bin etc_stunnel systemd_units; do
    # shellcheck disable=SC2012
    ls -1dt "$BACKUP_DIR/${prefix}_"* 2>/dev/null | tail -n +6 | while IFS= read -r old; do
        rm -rf "$old"
    done
done

# Simpan penunjuk ke backup terbaru. restore.sh memakai nama ini untuk
# mode default (tanpa RESTORE_TIMESTAMP). Tanpa symlink ini, restore
# default selalu melaporkan "folder backup tidak ditemukan".
ln -sfn "$BACKUP_DIR/etc_xray_$timestamp"      "$BACKUP_DIR/etc_xray-latest"
ln -sfn "$BACKUP_DIR/etc_v2ray_$timestamp"     "$BACKUP_DIR/etc_v2ray-latest"
ln -sfn "$BACKUP_DIR/var_log_xray_$timestamp"  "$BACKUP_DIR/var_log_xray-latest"
ln -sfn "$BACKUP_DIR/home_vps_$timestamp"      "$BACKUP_DIR/home_vps-latest"
ln -sfn "$BACKUP_DIR/usr_local_bin_$timestamp" "$BACKUP_DIR/usr_local_bin-latest"
ln -sfn "$BACKUP_DIR/etc_stunnel_$timestamp"   "$BACKUP_DIR/etc_stunnel-latest"
ln -sfn "$BACKUP_DIR/systemd_units_$timestamp" "$BACKUP_DIR/systemd_units-latest"

echo "[INFO] Backup selesai dan disimpan di: $BACKUP_DIR"

# BUG LAMA: baris terakhir script adalah `[ -f ... ] && cp ...`. Kalau file
# terakhir tidak ada, status keluar script = 1. Pemanggil yang memakai
# `set -e` (mis. menu) ikut berhenti padahal backup sukses. Paksa status 0.
exit 0
