#!/bin/bash
#======================++++=======================#
# Author    : BENJAMIN WICKMAN
# Supporter : TOKOMARD
# WhatsApp  : 6285941868955
# Discord   : benjaminwickman
# Github    : MrZodoxVpython
# Telegram  : MrZodoxVpython
# Instagram : Benjamin.Wickman
#======================++++=======================#
CONFIG_FILE="/etc/xray/config.json"
LOCKED_DATE_DIR="/etc/xray/locked_dates"
LOCKED_BACKUP_DIR="/etc/xray/locked_backup"
LOG_FILE="/var/log/xray/akuncontrol.log"

declare -A PROTOCOL_TAGS=(
  ["vmess"]="vmess vmessgrpc"
  ["vless"]="vless vlessgrpc"
  ["ss"]="ssws ssgrpc"
  ["trojan"]="trojanws trojangrpc"
)

# Pembuatan direktori dilakukan di dispatch bawah, bukan top-level.

log_action() {
  local action="$1"
  local user="$2"
  local proto="$3"
  local tag="$4"
  local timestamp
  timestamp=$(date '+%Y-%m-%d %H:%M:%S')
  echo "[$timestamp] [$action] [$proto] [$tag] $user" >> "$LOG_FILE"
}

save_original_date() {
  mkdir -p "$LOCKED_DATE_DIR" 2>/dev/null || return 1
  echo "$3" > "$LOCKED_DATE_DIR/${1}_${2}.date" || return 1
}

save_backup_line() {
  mkdir -p "$LOCKED_BACKUP_DIR" 2>/dev/null || return 1
  echo "$3" > "$LOCKED_BACKUP_DIR/${1}_${2}.txt" || return 1
}

auto_lock_accounts() {
  local today_ts
  today_ts=$(date +%s)
  local locked_any=false

  for proto in "${!PROTOCOL_TAGS[@]}"; do
    for tag in ${PROTOCOL_TAGS[$proto]}; do
      tag_line_num=$(grep -n "^#$tag\$" "$CONFIG_FILE" | cut -d: -f1)
      [[ -z "$tag_line_num" ]] && continue

      total_lines=$(wc -l < "$CONFIG_FILE")
      next_tag_line_num=$(grep -n "^#\w\+" "$CONFIG_FILE" | cut -d: -f1 | awk -v start="$tag_line_num" '$1 > start {print $1; exit}')
      [[ -z "$next_tag_line_num" ]] && next_tag_line_num=$((total_lines + 1))

      mapfile -t block_lines < <(sed -n "$((tag_line_num + 1)),$((next_tag_line_num - 1))p" "$CONFIG_FILE")

      if [[ "$proto" == "trojan" ]]; then
        for i in "${!block_lines[@]}"; do
          line="${block_lines[i]}"
          if [[ "$line" =~ ^#![[:space:]]*([a-zA-Z0-9_]+)[[:space:]]+([0-9]{4}-[0-9]{2}-[0-9]{2})$ ]]; then
            username="${BASH_REMATCH[1]}"
            exp="${BASH_REMATCH[2]}"
            exp_ts=$(date -d "$exp" +%s 2>/dev/null)
            if [[ -z "$exp_ts" ]]; then
              echo "⚠ Gagal parsing tanggal untuk user $username di $tag: $exp"
              continue
            fi
            if (( exp_ts < today_ts )); then
              next_index=$((i+1))
              next_line=""
              if (( next_index < ${#block_lines[@]} )); then
                next_line="${block_lines[next_index]}"
              fi
              abs_line_num=$((tag_line_num + 1 + i))

              # Fail-closed: jangan sentuh config kalau backup gagal.
              if ! save_original_date "$username" "$tag" "$exp" \
                 || ! save_backup_line "$username" "$tag" "$next_line"; then
                echo "❌ Gagal backup '$username' ($tag) — dilewati" >&2
                continue
              fi

# Helper lock mungkin belum terpasang (instalasi lama, atau
# ins-xray.sh versi lama). Tanpa fallback ini `xray_lock` menjadi
# command-not-found dan `|| exit 1` mematikan menu add/del akun.
if [ -r /usr/local/lib/vps-update/xray-lock.sh ]; then
    . /usr/local/lib/vps-update/xray-lock.sh
fi
command -v xray_lock >/dev/null 2>&1 || xray_lock() { return 0; }
xray_lock 30 || exit 1
              if ! sed -i "${abs_line_num}s/[0-9]\{4\}-[0-9]\{2\}-[0-9]\{2\}\$/locked/" "$CONFIG_FILE" \
                 || ! sed -i "$((abs_line_num + 1))s@\"password\"[[:space:]]*:[[:space:]]*\"[^\"]*\"@\"password\": \"locked\"@" "$CONFIG_FILE"; then
                echo "❌ Gagal menulis config untuk '$username' ($tag)" >&2
                continue
              fi

              log_action "LOCK" "$username" "$proto" "$tag"
              locked_any=true
              echo "✅ Akun '$username' (expired $exp) dikunci di $tag"
            fi
          fi
        done
      else
        for i in "${!block_lines[@]}"; do
          line="${block_lines[i]}"
          if [[ ("$proto" == "vless" && "$line" =~ ^#\&[[:space:]]*([a-zA-Z0-9_]+)[[:space:]]+([0-9]{4}-[0-9]{2}-[0-9]{2})$) ||
      ("$proto" == "ss" && "$line" =~ ^#\$[[:space:]]*([a-zA-Z0-9_]+)[[:space:]]+([0-9]{4}-[0-9]{2}-[0-9]{2})$) ||
      ("$proto" == "vmess" && "$line" =~ ^###[[:space:]]+([a-zA-Z0-9_]+)[[:space:]]+([0-9]{4}-[0-9]{2}-[0-9]{2})$) ]]; then

            username="${BASH_REMATCH[1]}"
            exp="${BASH_REMATCH[2]}"
            exp_ts=$(date -d "$exp" +%s 2>/dev/null)
            if [[ -z "$exp_ts" ]]; then
              echo "⚠ Gagal parsing tanggal untuk user $username di $tag: $exp"
              continue
            fi
            next_index=$((i+1))
            next_line=""
            if (( next_index < ${#block_lines[@]} )); then
              next_line="${block_lines[next_index]}"
            fi
            if (( exp_ts < today_ts )) && [[ "$next_line" != "##LOCK##" ]]; then
              # Baris yang diganti adalah baris CONFIG (tepat setelah marker),
              # bukan baris marker. Dulu `abs_line_num` menunjuk baris marker
              # sehingga marker "### user tanggal" TERHAPUS dan diganti
              # ##LOCK## -> username hilang dan acc-control.sh tidak bisa
              # menemukan akun itu lagi untuk di-unlock.
              abs_line_num=$((tag_line_num + 1 + i + 1))

              # Fail-closed: jangan hapus baris config kalau backup gagal.
              if ! save_original_date "$username" "$tag" "$exp" \
                 || ! save_backup_line "$username" "$tag" "$next_line"; then
                echo "❌ Gagal backup '$username' ($tag) — dilewati" >&2
                continue
              fi

              if ! sed -i "${abs_line_num}d" "$CONFIG_FILE" \
                 || ! sed -i "$((abs_line_num))i ##LOCK##" "$CONFIG_FILE"; then
                echo "❌ Gagal menulis config untuk '$username' ($tag)" >&2
                continue
              fi

              log_action "LOCK" "$username" "$proto" "$tag"
              locked_any=true
              echo "✅ Akun '$username' (expired $exp) dikunci di $tag"
            fi
          fi
        done
      fi
    done
  done

  if $locked_any; then
    # Validasi dulu: bila hasil edit merusak JSON, restart akan mematikan
    # xray dan SEMUA akun down. Lebih baik berhenti dengan pesan jelas.
    if command -v xray >/dev/null 2>&1 && ! xray -test -config "$CONFIG_FILE" >/dev/null 2>&1; then
      echo "❌ config.json tidak valid setelah auto-lock — xray TIDAK di-restart." >&2
      echo "   Periksa $CONFIG_FILE dan backup di $LOCKED_BACKUP_DIR" >&2
      return 1
    fi
    echo "🔄 Restarting Xray service..."
    if ! systemctl restart xray; then
      echo "❌ Gagal restart xray — periksa /etc/xray/config.json" >&2
      return 1
    fi
  fi

}

# --- Dispatch ---
# `--run` (dipakai cron) menjalankan auto-lock langsung tanpa menu.
# Tanpa argumen tetap dijalankan, untuk kompatibilitas.
case "${1:-}" in
  --run|"")
    # Preflight: dulu script lanjut walau config tak terbaca / log tak bisa
    # dibuat. Akibatnya cron "sukses" tanpa melakukan apa pun, dan pesan
    # Permission denied berulang tiap menit tanpa ada yang tahu.
    if [[ ! -r "$CONFIG_FILE" ]]; then
      echo "❌ Tidak bisa membaca $CONFIG_FILE (jalankan sebagai root)" >&2
      exit 1
    fi
    if ! mkdir -p "$LOCKED_DATE_DIR" "$LOCKED_BACKUP_DIR" "$(dirname "$LOG_FILE")" 2>/dev/null; then
      echo "❌ Tidak bisa membuat direktori backup/log" >&2
      exit 1
    fi
    if ! touch "$LOG_FILE" 2>/dev/null; then
      echo "❌ Tidak bisa membuat $LOG_FILE" >&2
      exit 1
    fi
    auto_lock_accounts
    ;;
  --help|-h)
    echo "Usage: $0 [--run]"
    echo "  --run   jalankan auto-lock akun sekarang (dipakai cron)"
    ;;
  *)
    echo "Argumen tidak dikenal: $1" >&2
    echo "Usage: $0 [--run]" >&2
    exit 2
    ;;
esac
