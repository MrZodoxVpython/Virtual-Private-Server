#!/bin/bash
# Kirim notifikasi Telegram. Kredensial TIDAK boleh di-hardcode di repo.
#
# Set lewat environment:
#   export TELEGRAM_BOT_TOKEN="123456:ABC..."
#   export TELEGRAM_CHAT_ID="123456789"
# atau simpan di /etc/xray/.telegram (chmod 600):
#   TELEGRAM_BOT_TOKEN=...
#   TELEGRAM_CHAT_ID=...

TOKEN="${TELEGRAM_BOT_TOKEN:-}"
CHAT_ID="${TELEGRAM_CHAT_ID:-}"

if [ -z "$TOKEN" ] || [ -z "$CHAT_ID" ]; then
    if [ -r /etc/xray/.telegram ]; then
        # shellcheck disable=SC1091
        . /etc/xray/.telegram
        TOKEN="${TELEGRAM_BOT_TOKEN:-}"
        CHAT_ID="${TELEGRAM_CHAT_ID:-}"
    fi
fi

send_notification() {
    local message="$1"
    if [ -z "$TOKEN" ] || [ -z "$CHAT_ID" ]; then
        echo "[notify] TELEGRAM_BOT_TOKEN / TELEGRAM_CHAT_ID belum diset — notifikasi dilewati." >&2
        return 0
    fi
    # BUG LAMA: tanpa timeout, pemanggil menggantung bila Telegram lambat/diblokir.
    curl -s --connect-timeout 5 --max-time 15 \
        -X POST "https://api.telegram.org/bot${TOKEN}/sendMessage" \
        -d chat_id="${CHAT_ID}" \
        -d text="$message" \
        -d parse_mode="HTML" >/dev/null 2>&1 || {
            echo "[notify] gagal mengirim notifikasi Telegram." >&2
            return 1
        }
}

# Catatan: file ini adalah LIBRARY, bukan installer.
# Dulu berisi `apt-get install -y package1 package2 package3` (literal, pasti
# gagal) dan langsung mengirim notifikasi hanya dengan `source`.
# Pakai dengan:  source /usr/bin/botNotification.sh && send_notification "pesan"
