#!/bin/bash
# =============================================================================
# backup.sh — backup konfigurasi VPN ke Google Drive
#
# PERBAIKAN KEAMANAN (dari versi lama):
#   - arsip berisi /etc/shadow, /etc/ssh host key, private key Xray.
#     Versi lama: chmod 755 + chown www-data  ->  SIAPA PUN bisa unduh
#     lewat web server. Sekarang: chmod 600, owner root, tidak pernah
#     diletakkan di document root.
#   - arsip dienkripsi (gpg symmetric) sebelum upload, karena Google Drive
#     bukan tempat menyimpan /etc/shadow dalam bentuk plaintext.
#   - token OAuth disimpan chmod 600 dan tidak di-echo ke layar.
# =============================================================================
set -uo pipefail

RCLONE_CONF="/root/.config/rclone/rclone.conf"
TOKEN_FILE="/etc/xray/token.json"
BACKUP_PARENT="/root/backup-vpn"
BACKUP_DIR="${BACKUP_PARENT}/etc"
BACKUP_FILE="/root/backup-vpn.tar.gz"
BACKUP_ENC="/root/backup-vpn.tar.gz.gpg"

umask 077

if [ "${EUID}" -ne 0 ]; then
    echo "❌ Harus dijalankan sebagai root!"
    exit 1
fi

# Cek dependency SEBELUM dipakai (jq dipakai untuk memvalidasi token di bawah).
for _dep in jq gpg tar rclone; do
    if ! command -v "$_dep" >/dev/null 2>&1; then
        echo "❌ '$_dep' belum terpasang. Install dulu:"
        echo "   apt install -y $_dep"
        exit 1
    fi
done

mkdir -p /etc/xray
# JANGAN 700. xray.service berjalan sebagai User=www-data dan harus bisa
# menembus /etc/xray untuk membaca config.json + xray.crt/key. 700 root:root
# membuat Xray MATI setelah backup dijalankan. Samakan dengan update.sh.
if [ "$(stat -c '%a' /etc/xray 2>/dev/null)" != "750" ]; then
    chmod 750 /etc/xray 2>/dev/null || true
    if getent group www-data >/dev/null 2>&1; then
        chgrp www-data /etc/xray 2>/dev/null || true
    fi
fi

read -rp "📛 Masukkan nama VPS (contoh: SGDO-2DEV): " VPS_NAME
[ -n "$VPS_NAME" ] || { echo "❌ Nama VPS tidak boleh kosong"; exit 1; }

# --- token OAuth ---
if [ -s "$TOKEN_FILE" ]; then
    echo "🔄 Menggunakan token JSON yang sudah disimpan..."
    TOKEN_JSON=$(<"$TOKEN_FILE")
else
    echo "🔑 Masukkan isi lengkap TOKEN JSON (satu baris, mulai { diakhiri }):"
    read -r TOKEN_JSON
    if ! printf '%s' "$TOKEN_JSON" | jq .access_token &>/dev/null; then
        echo "❌ Token JSON tidak valid!"
        exit 1
    fi
    printf '%s' "$TOKEN_JSON" > "$TOKEN_FILE"
    chmod 600 "$TOKEN_FILE"
    echo "✅ Token JSON disimpan di $TOKEN_FILE (chmod 600)"
fi

# (rclone sudah diperiksa bersama dependency lain di atas)

mkdir -p "$(dirname "$RCLONE_CONF")"
chmod 700 "$(dirname "$RCLONE_CONF")"
cat > "$RCLONE_CONF" <<EOF
[GDRIVE]
type = drive
scope = drive
token = $TOKEN_JSON
team_drive =
EOF
chmod 600 "$RCLONE_CONF"

# --- kumpulkan data ---
echo "📦 Mengumpulkan konfigurasi..."
rm -rf "$BACKUP_PARENT"
mkdir -p "$BACKUP_DIR"
chmod 700 "$BACKUP_PARENT" "$BACKUP_DIR"

for p in /etc/xray /etc/v2ray /etc/cron.d /etc/systemd/system; do
    [ -e "$p" ] && cp -a "$p" "$BACKUP_DIR/" 2>/dev/null
done
for f in /etc/passwd /etc/shadow /etc/group /etc/gshadow; do
    [ -e "$f" ] && cp -a "$f" "$BACKUP_DIR/" 2>/dev/null
done
# host key SSH bersifat rahasia -> ikut, tapi arsip dienkripsi
[ -d /etc/ssh ] && cp -a /etc/ssh "$BACKUP_DIR/" 2>/dev/null

echo "🗜 Membuat arsip..."
tar -czf "$BACKUP_FILE" -C /root backup-vpn
chmod 600 "$BACKUP_FILE"

if [ ! -s "$BACKUP_FILE" ]; then
    echo "❌ File backup gagal dibuat."
    exit 1
fi

# --- enkripsi sebelum upload ---
# Passphrase: env BACKUP_PASSPHRASE, atau file /etc/xray/.backup_pass (chmod 600)
PASS="${BACKUP_PASSPHRASE:-}"
if [ -z "$PASS" ] && [ -r /etc/xray/.backup_pass ]; then
    PASS="$(tr -d '\n' < /etc/xray/.backup_pass)"
fi
if [ -z "$PASS" ]; then
    echo "🔐 Masukkan passphrase enkripsi arsip (wajib, jangan sampai lupa):"
    read -rs PASS
    echo
    [ -n "$PASS" ] || { echo "❌ Passphrase kosong — backup dibatalkan (arsip berisi /etc/shadow)."; rm -f "$BACKUP_FILE"; exit 1; }
fi

if ! printf '%s' "$PASS" | gpg --batch --yes --passphrase-fd 0 \
        --symmetric --cipher-algo AES256 -o "$BACKUP_ENC" "$BACKUP_FILE" 2>/dev/null; then
    echo "❌ Enkripsi gagal — backup dibatalkan."
    rm -f "$BACKUP_FILE" "$BACKUP_ENC"
    exit 1
fi
chmod 600 "$BACKUP_ENC"
rm -f "$BACKUP_FILE"

# --- upload ---
GDRIVE_FOLDER="TOKOMARD/Backup-VPS/$VPS_NAME"
echo "☁ Mengupload ke Google Drive: $GDRIVE_FOLDER"
if ! rclone --config="$RCLONE_CONF" copy "$BACKUP_ENC" "GDRIVE:$GDRIVE_FOLDER" --progress; then
    echo "❌ Upload ke Google Drive gagal! Arsip tetap di $BACKUP_ENC (chmod 600)"
    exit 1
fi
echo "✅ Upload berhasil: $GDRIVE_FOLDER/$(basename "$BACKUP_ENC")"

# --- bersihkan ---
rm -rf "$BACKUP_PARENT" "$BACKUP_FILE" "$BACKUP_ENC"
echo "✅ Backup selesai (terenkripsi AES256, tidak pernah world-readable)."
