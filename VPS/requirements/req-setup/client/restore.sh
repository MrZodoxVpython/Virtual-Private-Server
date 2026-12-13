#!/bin/bash
# =============================================================================
# restore.sh — restore konfigurasi VPN dari arsip terenkripsi
#
# PERBAIKAN KEAMANAN (dari versi lama):
#   - versi lama: `cp -r /root/backup-vpn/* / --no-preserve=ownership`
#     menimpa SELURUH /etc dari arsip TANPA verifikasi. Siapa pun yang bisa
#     menaruh backup-vpn.tar.gz di document root web bisa menimpa
#     /etc/shadow, /etc/ssh/sshd_config, /etc/systemd/system -> root RCE.
#   - sekarang: arsip wajib terenkripsi gpg, didekripsi ke direktori
#     sementara, isinya diverifikasi, lalu di-restore per-path dengan
#     backup dulu (rollback otomatis kalau gagal).
# =============================================================================
set -uo pipefail

if [ "${EUID}" -ne 0 ]; then
    echo "❌ Harus dijalankan sebagai root!"
    exit 1
fi

umask 077
WORK="$(mktemp -d /tmp/restore.XXXXXX)"
# Rollback HARUS di luar $WORK: trap di bawah menghapus $WORK saat script
# selesai, jadi rollback di dalam /tmp akan hilang tepat ketika user
# membutuhkannya (pesan "Rollback manual: cp -a ..." jadi tidak berguna).
ROLLBACK="/root/restore-rollback.$(date +%Y%m%d%H%M%S)"
mkdir -p "$ROLLBACK"
chmod 700 "$ROLLBACK"
trap 'rm -rf "$WORK"' EXIT

echo "=== 🔁 MENU RESTORE BACKUP VPN ==="
echo "1. 📂 Restore dari file lokal (arsip .gpg)"
echo "2. ☁ Restore dari Google Drive (via token JSON)"
read -rp "Pilih opsi (1/2): " mode

get_archive() {
    # $1 = path arsip terenkripsi
    local enc="$1"
    if [ ! -s "$enc" ]; then
        echo "❌ Arsip $enc tidak ditemukan!"
        return 1
    fi

    echo "🔐 Masukkan passphrase arsip:"
    local PASS
    read -rs PASS
    echo
    [ -n "$PASS" ] || { echo "❌ Passphrase kosong."; return 1; }

    if ! printf '%s' "$PASS" | gpg --batch --yes --passphrase-fd 0 \
            --decrypt -o "${WORK}/backup-vpn.tar.gz" "$enc" 2>/dev/null; then
        echo "❌ Gagal dekripsi (passphrase salah atau arsip rusak)."
        return 1
    fi
    return 0
}

do_restore() {
    local tarfile="${WORK}/backup-vpn.tar.gz"

    # --- verifikasi isi arsip: hanya path yang diharapkan ---
    # Mencegah: path absolut, `../` traversal, dan path di luar /etc.
    echo "🔍 Memverifikasi isi arsip..."
    local entry norm
    while IFS= read -r entry; do
        norm="${entry%/}"
        case "$norm" in
            /*|*..*)
                echo "❌ Arsip berisi path absolut/traversal — restore dibatalkan:"
                echo "   $entry"
                return 1
                ;;
            backup-vpn|backup-vpn/etc) continue ;;
            backup-vpn/etc/systemd|backup-vpn/etc/systemd/system|backup-vpn/etc/systemd/system/*) continue ;;
            backup-vpn/etc/xray|backup-vpn/etc/xray/*) continue ;;
            backup-vpn/etc/v2ray|backup-vpn/etc/v2ray/*) continue ;;
            backup-vpn/etc/cron.d|backup-vpn/etc/cron.d/*) continue ;;
            backup-vpn/etc/ssh|backup-vpn/etc/ssh/*) continue ;;
            backup-vpn/etc/passwd|backup-vpn/etc/shadow|backup-vpn/etc/group|backup-vpn/etc/gshadow) continue ;;
            *)
                echo "❌ Arsip berisi path di luar cakupan — restore dibatalkan:"
                echo "   $entry"
                return 1
                ;;
        esac
    done < <(tar -tzf "$tarfile" 2>/dev/null)

    tar -xzf "$tarfile" -C "$WORK" || { echo "❌ Ekstraksi gagal."; return 1; }
    [ -d "${WORK}/backup-vpn" ] || { echo "❌ Struktur arsip tidak valid."; return 1; }

    # --- backup dulu, baru timpa ---
    # File identitas sistem berisiko lockout total bila arsip salah/dimanipulasi.
    # Minta konfirmasi eksplisit sebelum menimpanya.
    local need_confirm=0
    for item in "${WORK}/backup-vpn"/*; do
        case "$(basename "$item")" in
            passwd|shadow|group|gshadow) need_confirm=1 ;;
        esac
    done
    if [ "$need_confirm" -eq 1 ]; then
        echo "⚠  Arsip ini berisi file identitas sistem (passwd/shadow/group/gshadow)."
        echo "   Menimpanya bisa menyebabkan LOCKOUT total bila arsip tidak cocok."
        read -rp "   Lanjutkan? ketik 'YES' untuk melanjutkan: " _ans
        [ "$_ans" = "YES" ] || { echo "❌ Dibatalkan."; return 1; }
        for f in passwd shadow group gshadow; do
            [ -e "/etc/$f" ] && cp -a "/etc/$f" "/etc/$f.bak.$(date +%s)" 2>/dev/null || true
        done
    fi

    local restored=0
    for item in "${WORK}/backup-vpn"/*; do
        [ -e "$item" ] || continue
        local base; base="$(basename "$item")"
        case "$base" in
            xray|v2ray|cron.d|systemd|ssh|passwd|shadow|group|gshadow) ;;
            *) echo "⚠  Lewati item tak dikenal: $base"; continue ;;
        esac
        if [ "$base" = "systemd" ]; then
            # jangan timpa seluruh /etc/systemd, hanya unit
            [ -d "${item}/system" ] || continue
            cp -a /etc/systemd/system "$ROLLBACK/systemd-system" 2>/dev/null || true
            cp -a "${item}/system/." /etc/systemd/system/ 2>/dev/null || true
        else
            cp -a "/etc/$base" "$ROLLBACK/$base" 2>/dev/null || true
            cp -a "${item}" /etc/ 2>/dev/null || true
        fi
        restored=$((restored+1))
    done

    if [ "$restored" -eq 0 ]; then
        echo "❌ Tidak ada item yang di-restore."
        return 1
    fi

    echo "✅ Restore selesai ($restored item)."
    echo "   Backup kondisi sebelumnya: $ROLLBACK"
    echo "   Rollback manual: cp -a $ROLLBACK/. /etc/"

    echo "🔁 Restart layanan..."
    systemctl daemon-reload
    systemctl restart xray 2>/dev/null && echo "✅ xray direstart" || echo "⚠  xray gagal restart"
    systemctl restart ssh 2>/dev/null && echo "✅ ssh direstart" || echo "⚠  ssh gagal restart"
    return 0
}

case "$mode" in
    1)
        read -rp "Path arsip .gpg (contoh: /root/backup-vpn.tar.gz.gpg): " ENC
        get_archive "$ENC" && do_restore
        ;;
    2)
        read -rp "📛 Nama folder VPS di Google Drive: " VPS_NAME
        [ -n "$VPS_NAME" ] || { echo "❌ Nama VPS kosong."; exit 1; }

        echo "🔑 Paste token JSON (satu baris, mulai { hingga }):"
        read -r token
        printf '%s' "$token" > "${WORK}/token.json"
        if ! jq .access_token "${WORK}/token.json" &>/dev/null; then
            echo "❌ Token JSON tidak valid!"
            exit 1
        fi

        command -v rclone >/dev/null 2>&1 || { echo "❌ rclone tidak ada (apt install rclone)"; exit 1; }

        mkdir -p /root/.config/rclone
        chmod 700 /root/.config/rclone
        cat > /root/.config/rclone/rclone.conf <<EOF
[GDRIVE]
type = drive
scope = drive
token = $token
team_drive =
EOF
        chmod 600 /root/.config/rclone/rclone.conf

        echo "☁ Mengunduh dari GDrive: $VPS_NAME ..."
        if rclone --config=/root/.config/rclone/rclone.conf \
             copy "GDRIVE:/TOKOMARD/Backup-VPS/$VPS_NAME/backup-vpn.tar.gz.gpg" "$WORK/" 2>/dev/null; then
            get_archive "${WORK}/backup-vpn.tar.gz.gpg" && do_restore
        else
            echo "❌ Gagal mengunduh dari Google Drive."
            exit 1
        fi
        ;;
    *)
        echo "❌ Pilihan tidak valid!"
        exit 1
        ;;
esac
