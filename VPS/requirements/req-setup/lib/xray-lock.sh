#!/bin/bash
#=================================================
#   XRAY CONFIG LOCK — helper bersama
#
#   KENAPA FILE INI ADA
#   /etc/xray/config.json ditulis oleh banyak proses: add-*.sh, del-*.sh,
#   renew-*.sh, trial*.sh, acc-control.sh, auto-locked.sh (cron harian), dan
#   menu 7 (restore_via_key). Semuanya read-modify-write lewat sed/awk.
#   Tanpa penguncian, cron auto-lock yang berjalan bersamaan dengan admin
#   yang menambah akun bisa saling menimpa -> akun hilang atau config korup.
#
#   PEMAKAIAN
#     . /usr/local/lib/vps-update/xray-lock.sh
#     xray_lock || exit 1        # ambil lock (tunggu maks 30 detik)
#     ...ubah config...
#     xray_unlock                # opsional; lock dilepas saat script selesai
#
#   Lock bersifat advisory per-file (flock pada fd 9). Bila flock tidak
#   tersedia, fungsi tetap berhasil (degradasi aman, bukan crash).
#=================================================

XRAY_CONFIG_LOCK="${XRAY_CONFIG_LOCK:-/run/xray-config.lock}"

xray_lock() {
    local timeout="${1:-30}"
    if ! command -v flock >/dev/null 2>&1; then
        return 0
    fi
    # /run bisa tidak bisa ditulis (bukan root). Cari lokasi yang bisa dipakai.
    local lockfile="$XRAY_CONFIG_LOCK"
    if ! { mkdir -p "$(dirname "$lockfile")" 2>/dev/null && : >>"$lockfile" 2>/dev/null; } 2>/dev/null; then
        lockfile="${TMPDIR:-/tmp}/xray-config.lock"
    fi
    # fd 9 dibuka sekali per proses; exec menjaga fd tetap terbuka.
    exec 9>>"$lockfile" 2>/dev/null || return 0
    if ! flock -w "$timeout" 9; then
        echo "❌ config.json sedang diubah proses lain (timeout ${timeout}s)." >&2
        return 1
    fi
    return 0
}

xray_unlock() {
    flock -u 9 2>/dev/null || true
    exec 9>&- 2>/dev/null || true
}

#---------------------------------------------------------------------
#   BACKUP + VALIDASI
#
#   Skrip add/trial sudah mem-backup config sebelum menulis, tetapi skrip
#   del-*.sh tidak. Bila pola sed salah (nama user mengandung karakter
#   regex, atau config sudah setengah rusak), config bisa hancur tanpa
#   salinan untuk dipulihkan. Fungsi di bawah menutup celah itu.
#---------------------------------------------------------------------

XRAY_CONFIG_FILE="${XRAY_CONFIG_FILE:-/etc/xray/config.json}"

# Salin config ke <config>.bak. Gagal (return 1) bila config tidak ada.
xray_config_backup() {
    local cfg="$XRAY_CONFIG_FILE"
    [ -f "$cfg" ] || return 1
    cp -f "$cfg" "${cfg}.bak" 2>/dev/null || return 1
    return 0
}

# Validasi dengan `xray -test`, lalu restart hanya bila valid.
# CATATAN: config.json sengaja memuat komentar '#' (marker akun), jadi
# JANGAN divalidasi dengan json.load — parser JSON akan menolaknya.
xray_config_restart() {
    local cfg="$XRAY_CONFIG_FILE"
    if command -v xray >/dev/null 2>&1; then
        if ! xray -test -config "$cfg" >/dev/null 2>&1; then
            echo "❌ config.json tidak valid — perubahan dibatalkan." >&2
            [ -f "${cfg}.bak" ] && cp -f "${cfg}.bak" "$cfg"
            return 1
        fi
    fi
    systemctl restart xray >/dev/null 2>&1
    return 0
}
