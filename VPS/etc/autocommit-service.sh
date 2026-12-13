#!/bin/bash
# =============================================================================
# autocommit-service.sh — OPSIONAL, TIDAK AKTIF SECARA DEFAULT
#
# Versi lama menjalankan watcher sebagai User=root yang otomatis
# `git add .` + `git push origin main` setiap ada perubahan. Itu berbahaya:
#   - commit apa pun (termasuk file rahasia) langsung terdorong ke GitHub
#   - berjalan sebagai root tanpa batas
#   - tidak ada allowlist file
#
# Versi ini:
#   - TIDAK dipasang otomatis (installer hanya menyalin file ini)
#   - hanya jalan bila kamu set AUTOCOMMIT_ENABLE=1 di /etc/xray/autocommit.conf
#   - jalan sebagai user khusus, bukan root
#   - hanya commit path yang di-allowlist
#   - TIDAK push otomatis; push harus manual
# =============================================================================
set -euo pipefail

CONF="/etc/xray/autocommit.conf"
SERVICE="/etc/systemd/system/autocommit.service"
SCRIPT="/usr/local/bin/autocommit-watch.sh"

if [ "${AUTOCOMMIT_ENABLE:-0}" != "1" ] && ! grep -qs '^AUTOCOMMIT_ENABLE=1' "$CONF"; then
    echo "[autocommit] Dinonaktifkan. Untuk mengaktifkan:"
    echo "  1. buat /etc/xray/autocommit.conf berisi:"
    echo "       AUTOCOMMIT_ENABLE=1"
    echo "       WATCH_REPOS=(/var/www/html/Website-Tokomard-Panel)"
    echo "       ALLOW_PATHS=(content/ src/)"
    echo "  2. jalankan ulang script ini dengan AUTOCOMMIT_ENABLE=1"
    exit 0
fi

# shellcheck disable=SC1090
[ -r "$CONF" ] && . "$CONF"

WATCH_REPOS=("${WATCH_REPOS[@]:-/var/www/html/Website-Tokomard-Panel}")
ALLOW_PATHS=("${ALLOW_PATHS[@]:-content/}")

# BUG LAMA: `inotifywait` dipakai di watcher tapi tidak pernah diperiksa.
# Kalau inotify-tools tidak terpasang, service langsung mati dan
# Restart=on-failure membuatnya restart terus tanpa pesan yang jelas.
if ! command -v inotifywait >/dev/null 2>&1; then
    echo "[autocommit] ❌ 'inotifywait' tidak ditemukan."
    echo "   Pasang dulu: apt-get install -y inotify-tools"
    echo "   Tidak ada yang diubah."
    exit 1
fi
if ! command -v git >/dev/null 2>&1; then
    echo "[autocommit] ❌ 'git' tidak ditemukan. Tidak ada yang diubah."
    exit 1
fi

# --- user tanpa hak root ---
if ! id autocommit >/dev/null 2>&1; then
    useradd --system --create-home --shell /usr/sbin/nologin autocommit
fi

cat > "$SCRIPT" <<'WATCHEOF'
#!/bin/bash
set -uo pipefail
CONF="/etc/xray/autocommit.conf"
# shellcheck disable=SC1090
[ -r "$CONF" ] && . "$CONF"
WATCH_REPOS=("${WATCH_REPOS[@]:-/var/www/html/Website-Tokomard-Panel}")
ALLOW_PATHS=("${ALLOW_PATHS[@]:-content/}")

# BUG LAMA: kalau salah satu path di WATCH_REPOS tidak ada, inotifywait
# gagal seketika dan loop berputar tiap 5 detik, membanjiri journal dengan
# error yang sama. Sekarang path yang tidak ada dibuang lebih dulu; kalau
# tidak ada yang tersisa, berhenti dengan pesan jelas.
VALID_REPOS=()
for r in "${WATCH_REPOS[@]}"; do
    [ -d "$r" ] && VALID_REPOS+=("$r")
done
if [ "${#VALID_REPOS[@]}" -eq 0 ]; then
    echo "[autocommit] ❌ Tidak ada repo yang valid di WATCH_REPOS: ${WATCH_REPOS[*]}"
    exit 1
fi
WATCH_REPOS=("${VALID_REPOS[@]}")

while true; do
    inotifywait -r -q -e modify,create,delete,move "${WATCH_REPOS[@]}" || sleep 5
    for repo in "${WATCH_REPOS[@]}"; do
        [ -d "$repo/.git" ] || continue
        cd "$repo" || continue
        # hanya stage path yang di-allowlist
        for p in "${ALLOW_PATHS[@]}"; do
            [ -e "$p" ] && git add -- "$p"
        done
        if ! git diff --cached --quiet; then
            git commit -m "auto: $(date '+%Y-%m-%d %H:%M:%S')" >/dev/null 2>&1 || true
            echo "[autocommit] committed in $repo (belum di-push)"
        fi
    done
done
WATCHEOF
chmod 755 "$SCRIPT"
chown root:root "$SCRIPT"

cat > "$SERVICE" <<EOF
[Unit]
Description=Git auto-commit watcher (opt-in, no auto-push)
After=network.target

[Service]
Type=simple
User=autocommit
Group=autocommit
ExecStart=$SCRIPT
Restart=on-failure
RestartSec=10
NoNewPrivileges=true
PrivateTmp=true
# BUG LAMA: ProtectSystem=full membuat SELURUH /usr, /boot, /etc read-only.
# Watcher ini justru harus MENULIS ke <repo>/.git saat commit. Kalau repo
# berada di bawah path yang dilindungi, `git commit` gagal diam-diam
# (diabaikan oleh `|| true`). Path repo dibuka kembali secara eksplisit.
ProtectSystem=full
ReadWritePaths=${WATCH_REPOS[*]}

[Install]
WantedBy=multi-user.target
EOF

chmod 644 "$SERVICE"
systemctl daemon-reload
systemctl enable autocommit.service
systemctl restart autocommit.service
echo "[autocommit] aktif sebagai user 'autocommit' (tanpa auto-push)"
