#!/bin/bash
#==================================================#
# Author    : BENJAMIN WICKMAN
# Supporter : TOKOMARD
# WhatsApp  : 6285941868955
# Discord   : benjaminwickman
# Github    : MrZodoxVpython
# Telegram  : MrZodoxVpython
# Instagram : Benjamin.Wickman
#==================================================#

CONFIG_FILE="/etc/xray/config.json"
LOCKED_DATE_DIR="/etc/xray/locked_dates"
LOCKED_BACKUP_DIR="/etc/xray/locked_backup"
LOG_FILE="/var/log/xray/akuncontrol.log"
CRON_FILE="/etc/cron.d/auto-lock"

declare -A PROTOCOL_TAGS=(
  ["vmess"]="vmess vmessgrpc"
  ["vless"]="vless vlessgrpc"
  ["ss"]="ssws ssgrpc"
  ["trojan"]="trojanws trojangrpc"
)

setup_dirs_and_files() {
  # Dulu kegagalan mkdir/touch diabaikan: save_backup_line() lalu gagal
  # diam-diam dan akun yang dikunci TIDAK bisa di-unlock (baris config asli
  # tidak tersimpan).
  if ! mkdir -p "$LOCKED_DATE_DIR" "$LOCKED_BACKUP_DIR" "$(dirname "$LOG_FILE")" 2>/dev/null; then
    echo "❌ Tidak bisa membuat direktori backup/log." >&2
    return 1
  fi
  if ! touch "$LOG_FILE" 2>/dev/null; then
    echo "❌ Tidak bisa membuat $LOG_FILE." >&2
    return 1
  fi
  return 0
}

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
  echo "$3" > "$LOCKED_DATE_DIR/${1}_${2}.date" 2>/dev/null
}

save_backup_line() {
  echo "$3" > "$LOCKED_BACKUP_DIR/${1}_${2}.txt" 2>/dev/null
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

              # Fail-closed: kalau backup gagal, JANGAN sentuh config —
              # akun yang terkunci tanpa backup tidak bisa dipulihkan.
              if ! save_original_date "$username" "$tag" "$exp" \
                 || ! save_backup_line "$username" "$tag" "$next_line"; then
                echo "❌ Gagal backup '$username' ($tag) — dilewati" >&2
                continue
              fi

              . /usr/local/lib/vps-update/xray-lock.sh 2>/dev/null || true
              command -v xray_lock >/dev/null 2>&1 || xray_lock() { return 0; }
              xray_lock 30 || continue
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
          if [[ "$line" =~ ^###[[:space:]]+([a-zA-Z0-9_]+)[[:space:]]+([0-9]{4}-[0-9]{2}-[0-9]{2})$ ]]; then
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
              abs_line_num=$((tag_line_num + 1 + next_index))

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

  # Dulu TIDAK ADA restart sama sekali: config.json diubah tapi xray tetap
  # memakai config lama di memori, jadi akun expired tetap bisa login sampai
  # service di-restart manual/reboot. Bandingkan dengan auto-locked.sh.
  if $locked_any; then
    # Validasi dulu: kalau hasil edit merusak JSON, jangan restart — xray
    # akan mati dan SEMUA akun down.
    if command -v xray >/dev/null 2>&1 && ! xray -test -config "$CONFIG_FILE" >/dev/null 2>&1; then
      echo "❌ config.json tidak valid setelah auto-lock — xray TIDAK di-restart." >&2
      echo "   Periksa $CONFIG_FILE dan backup di $LOCKED_BACKUP_DIR" >&2
      return 1
    fi
    echo "🔄 Restarting Xray service..."
    if ! systemctl restart xray; then
      echo "❌ Gagal restart xray — periksa $CONFIG_FILE" >&2
      return 1
    fi
  fi
}

install_cronjob() {
  echo "Memasang cron job auto-lock di /etc/cron.d/auto-lock"
  # PENTING: /etc/xray/auto-lock.sh adalah acc-control.sh yang membuka MENU
  # interaktif. Dulu cron memanggilnya TANPA argumen -> cron menggantung
  # selamanya menunggu input. `--run` menjalankan auto-lock non-interaktif.
  # Output diarahkan ke log agar kegagalan tidak hilang.
  if ! cat > "$CRON_FILE" <<EOF
# Auto-lock Xray VPN accounts at midnight every day
0 0 * * * root /etc/xray/auto-lock.sh --run >> /var/log/auto-lock.log 2>&1
EOF
  then
    echo "❌ Gagal menulis ${CRON_FILE}"
    rm -f "$CRON_FILE" 2>/dev/null
    return 1
  fi
  chmod 644 "$CRON_FILE" || { echo "❌ Gagal chmod ${CRON_FILE}"; return 1; }
  echo "✅ Cron job terpasang."
}

show_usage() {
  echo "Usage:"
  echo "  $0          --> menjalankan auto-lock"
  echo "  $0 --install  --> setup direktori, file, dan pasang cron job"
}

if [[ "$1" == "--install" ]]; then
  echo "=== Memulai instalasi auto-lock ==="
  setup_dirs_and_files || { echo "❌ Instalasi dibatalkan."; exit 1; }
  install_cronjob || { echo "❌ Instalasi cron gagal."; exit 1; }
  echo "=== Instalasi selesai ==="
  exit 0
fi

# Jika bukan install, jalankan auto-lock normal
setup_dirs_and_files || { echo "❌ Setup direktori gagal."; exit 1; }
auto_lock_accounts

