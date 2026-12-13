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

declare -A PROTOCOL_TAGS=(
  ["vmess"]="vmess vmessgrpc"
  ["vless"]="vless vlessgrpc"
  ["ss"]="ssws ssgrpc"
  ["trojan"]="trojanws trojangrpc"
)

# Catatan: pembuatan direktori dilakukan di setup_dirs_and_files(),
# bukan di top-level — supaya `--help` tidak error saat bukan root.

function log_action() {
  local action="$1"
  local user="$2"
  local proto="$3"
  local tag="$4"
  local timestamp
  timestamp=$(date '+%Y-%m-%d %H:%M:%S')
  echo "[$timestamp] [$action] [$proto] [$tag] $user" >> "$LOG_FILE"
}

function list_locked_accounts() {
  local current_tag=""
  local locked_users=()
  local total_lines
  total_lines=$(wc -l < "$CONFIG_FILE")
  mapfile -t tag_lines < <(grep -n "^#\\w\+" "$CONFIG_FILE" | cut -d: -f1)
  tag_lines+=("$((total_lines + 1))")

  for ((i=0; i < ${#tag_lines[@]} -1; i++)); do
    local start_line=${tag_lines[i]}
    local end_line=${tag_lines[i+1]}
    current_tag=$(sed -n "${start_line}p" "$CONFIG_FILE" | sed 's/^#//')
    mapfile -t block_lines < <(sed -n "$((start_line + 1)),$((end_line - 1))p" "$CONFIG_FILE")

    for ((j=0; j < ${#block_lines[@]}; j++)); do
      line="${block_lines[j]}"
      if [[ "$line" =~ ^#![[:space:]]*([a-zA-Z0-9_]+)[[:space:]]+locked ]]; then
        username="${BASH_REMATCH[1]}"
        locked_users+=("$current_tag - $username")
      else
        # Marker non-trojan: "### / #& / #$  <user> <tanggal>" diikuti ##LOCK##
        read -r lprefix luser ldate _rest <<< "$line"
        if [[ ( "$lprefix" == "###" || "$lprefix" == "#&" || "$lprefix" == '#$' ) \
              && "$ldate" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
          next_index=$((j+1))
          if (( next_index < ${#block_lines[@]} )) && [[ "${block_lines[next_index]}" == "##LOCK##" ]]; then
            locked_users+=("$current_tag - $luser")
          fi
        fi
      fi
    done
  done

  if [[ ${#locked_users[@]} -eq 0 ]]; then
    echo "❌ Tidak ada akun yang dikunci."
  else
    echo "🔒 Daftar akun yang dikunci:"
    for entry in "${locked_users[@]}"; do
      echo " - $entry"
    done
  fi
}

# Prefix komentar penanda akun, sesuai yang ditulis script add-*.sh:
#   vmess  -> "###"  (xray/vmess/add-ws.sh)
#   vless  -> "#&"   (xray/vless/add-vless.sh)
#   ss     -> "#$"   (xray/shadowshocks/add-ssws.sh)
#   trojan -> "#!"   (token menempel di baris user, bukan marker terpisah)
# Dulu lock manual meng-hardcode "###" untuk SEMUA protokol, jadi akun
# vless ("#&") dan ss ("#$") tidak pernah ketemu -> "tidak ditemukan".
function account_marker_prefix() {
  case "$1" in
    vmess) printf '###' ;;
    vless) printf '#&' ;;
    ss)    printf '#$' ;;
    *)     printf '' ;;
  esac
}

function save_original_date() {
  mkdir -p "$LOCKED_DATE_DIR" 2>/dev/null || return 1
  echo "$3" > "$LOCKED_DATE_DIR/${1}_${2}.date" || return 1
}

function get_original_date() {
  local file="$LOCKED_DATE_DIR/${1}_${2}.date"
  [[ -f "$file" ]] && cat "$file" || echo ""
}

function remove_original_date() {
  rm -f "$LOCKED_DATE_DIR/${1}_${2}.date"
}

function save_backup_line() {
  # File ini berisi baris config ASLI termasuk password user dalam plaintext.
  # Dulu dibuat dengan umask default -> 0644 di /etc/xray (0755), sehingga
  # user lokal mana pun bisa membaca password semua akun yang di-lock.
  mkdir -p "$LOCKED_BACKUP_DIR" 2>/dev/null || return 1
  chmod 700 "$LOCKED_BACKUP_DIR" 2>/dev/null
  ( umask 077; echo "$3" > "$LOCKED_BACKUP_DIR/${1}_${2}.txt" ) || return 1
  chmod 600 "$LOCKED_BACKUP_DIR/${1}_${2}.txt" 2>/dev/null
}

function get_backup_line() {
  local file="$LOCKED_BACKUP_DIR/${1}_${2}.txt"
  [[ -f "$file" ]] && cat "$file" || echo ""
}

function remove_backup_line() {
  rm -f "$LOCKED_BACKUP_DIR/${1}_${2}.txt"
}

function escape_sed() {
  echo "$1" | sed -e 's/[\/&]/\\&/g'
}

function process_account_in_tag() {
  local target_user="$1"
  local target_user_esc="$2"
  local proto="$3"
  local tag="$4"
  local action="$5"

  total_lines=$(wc -l < "$CONFIG_FILE")
  tag_line_num=$(grep -n "^#$tag$" "$CONFIG_FILE" | head -n1 | cut -d: -f1)
  [[ -z "$tag_line_num" ]] && return 0

  next_tag_line_num=$(grep -n "^#\\w\+" "$CONFIG_FILE" | cut -d: -f1 | awk -v start="$tag_line_num" '$1 > start {print $1; exit}')
  [[ -z "$next_tag_line_num" ]] && next_tag_line_num=$((total_lines + 1))

  mapfile -t block_lines < <(sed -n "$((tag_line_num + 1)),$((next_tag_line_num - 1))p" "$CONFIG_FILE")

  if [[ "$proto" == "trojan" ]]; then
    local user_line_index=-1
    for i in "${!block_lines[@]}"; do
      if [[ "${block_lines[i]}" =~ ^#![[:space:]]*$target_user_esc[[:space:]]+([0-9]{4}-[0-9]{2}-[0-9]{2}|locked)$ ]]; then
        user_line_index=$i
        break
      fi
    done
    (( user_line_index == -1 )) && return 0

    local abs_line_num=$((tag_line_num + 1 + user_line_index))
    local next_line_index=$((user_line_index + 1))
    local next_line="${block_lines[next_line_index]}"

    if [[ "$action" == "lock" ]]; then
      [[ "${block_lines[user_line_index]}" =~ locked$ ]] && { echo "✅ Akun '$target_user' sudah dikunci di $tag."; return 2; }
      [[ "${block_lines[user_line_index]}" =~ ([0-9]{4}-[0-9]{2}-[0-9]{2})$ ]] && save_original_date "$target_user" "$tag" "${BASH_REMATCH[1]}"
      save_backup_line "$target_user" "$tag" "$next_line"

# Helper lock mungkin belum terpasang (instalasi lama, atau
# ins-xray.sh versi lama). Tanpa fallback ini `xray_lock` menjadi
# command-not-found dan `|| exit 1` mematikan menu add/del akun.
if [ -r /usr/local/lib/vps-update/xray-lock.sh ]; then
    . /usr/local/lib/vps-update/xray-lock.sh
fi
command -v xray_lock >/dev/null 2>&1 || xray_lock() { return 0; }
xray_lock 30 || exit 1
      sed -i "${abs_line_num}s/[0-9]\{4\}-[0-9]\{2\}-[0-9]\{2\}\$/locked/" "$CONFIG_FILE"
      sed -i "$((abs_line_num + 1))s@\"password\"[[:space:]]*:[[:space:]]*\"[^\"]*\"@\"password\": \"locked\"@" "$CONFIG_FILE"

      log_action "LOCK" "$target_user" "$proto" "$tag"
      echo "✅ Akun '$target_user' berhasil dikunci di $tag."
      return 1
    else
      [[ "${block_lines[user_line_index]}" =~ locked$ ]] || return 0

      local orig_date=$(get_original_date "$target_user" "$tag")
      local backup_line=$(get_backup_line "$target_user" "$tag")
      [[ -z "$orig_date" ]] && orig_date=$(date -d "+30 days" +"%Y-%m-%d")

      # Escape variabel untuk sed
      local orig_date_esc
      local backup_line_esc
      orig_date_esc=$(escape_sed "$orig_date")
      backup_line_esc=$(escape_sed "$backup_line")

      # Trojan TIDAK dihapus saat lock: tanggal diganti "locked" dan
      # password diganti "locked" (klien jadi tak bisa dipakai). Jadi unlock
      # harus MENGEMBALIKAN nilai, bukan menghapus baris config.
      # BUG LAMA: `sed i` menyisipkan backup SEBELUM baris lama tanpa
      # menghapusnya -> baris terduplikasi, dan bila backup kosong baris
      # config asli hilang.
      if ! sed -i "${abs_line_num}s@locked\$@${orig_date_esc}@" "$CONFIG_FILE"; then
        echo "❌ Gagal memulihkan tanggal '$target_user' ($tag)." >&2
        return 3
      fi

      local orig_pass
      orig_pass=$(printf '%s\n' "$backup_line" \
        | sed -n 's/.*"password"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
      if [[ -n "$orig_pass" ]]; then
        local orig_pass_esc
        orig_pass_esc=$(escape_sed "$orig_pass")
        if ! sed -i "$((abs_line_num + 1))s@\"password\": \"locked\"@\"password\": \"${orig_pass_esc}\"@" "$CONFIG_FILE"; then
          echo "❌ Gagal memulihkan password '$target_user' ($tag)." >&2
          return 3
        fi
      fi

      remove_original_date "$target_user" "$tag"
      remove_backup_line "$target_user" "$tag"
      log_action "UNLOCK" "$target_user" "$proto" "$tag"
      echo "✅ Akun '$target_user' berhasil dibuka kuncinya di $tag."
      return 1
    fi
  else
    local prefix
    prefix=$(account_marker_prefix "$proto")

    # Parse baris marker tanpa regex: "$prefix <user> <tanggal>".
    # Regex tidak dipakai karena prefix ss ("#$") bertabrakan dengan
    # anchor akhir-baris pada [[ =~ ]].
    local line_num_in_block=-1
    local muser mdate
    for i in "${!block_lines[@]}"; do
      read -r mprefix muser mdate _rest <<< "${block_lines[i]}"
      if [[ "$mprefix" == "$prefix" && "$muser" == "$target_user" && "$mdate" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
        line_num_in_block=$i
        break
      fi
    done
    (( line_num_in_block == -1 )) && return 0

    local next_line_index=$((line_num_in_block + 1))
    local abs_line_num=$((tag_line_num + 1 + next_line_index))
    local next_line="${block_lines[next_line_index]}"

    if [[ "$action" == "lock" ]]; then
      [[ "$next_line" == "##LOCK##" ]] && { echo "✅ Akun '$target_user' sudah dikunci di $tag."; return 2; }
      local save_date="$mdate"

      # Fail-closed: kalau backup/ tanggal gagal disimpan, JANGAN ubah config.
      # Dulu kegagalan ini diabaikan -> baris config terhapus permanen.
      if ! save_original_date "$target_user" "$tag" "$save_date" \
         || ! save_backup_line "$target_user" "$tag" "$next_line"; then
        echo "❌ Gagal menyimpan backup '$target_user' ($tag). Lock dibatalkan." >&2
        return 3
      fi

      sed -i "$abs_line_num"d "$CONFIG_FILE" \
        && sed -i "$((abs_line_num))i ##LOCK##" "$CONFIG_FILE" || {
          echo "❌ Gagal menulis $CONFIG_FILE saat mengunci '$target_user'." >&2
          return 3
        }

      log_action "LOCK" "$target_user" "$proto" "$tag"
      echo "✅ Akun '$target_user' berhasil dikunci di $tag."
      return 1
    else
      [[ "$next_line" == "##LOCK##" ]] || return 0

      local orig_line
      orig_line=$(get_backup_line "$target_user" "$tag")
      local orig_date=$(get_original_date "$target_user" "$tag")

      if [[ -z "$orig_line" ]]; then
        echo "❌ Backup baris '$target_user' ($tag) hilang — tidak bisa unlock." >&2
        return 3
      fi

      # Kembalikan marker bertanggal + baris config aslinya.
      local orig_date_esc
      orig_date_esc=$(escape_sed "$orig_date")
      local orig_line_esc
      orig_line_esc=$(escape_sed "$orig_line")

      sed -i "$((abs_line_num))d" "$CONFIG_FILE" \
        && sed -i "$((abs_line_num - 1))d" "$CONFIG_FILE" \
        && sed -i "$((abs_line_num - 1))i ${prefix} ${target_user} ${orig_date_esc}" "$CONFIG_FILE" \
        && sed -i "$((abs_line_num))i ${orig_line_esc}" "$CONFIG_FILE"

      remove_original_date "$target_user" "$tag"
      remove_backup_line "$target_user" "$tag"
      log_action "UNLOCK" "$target_user" "$proto" "$tag"
      echo "✅ Akun '$target_user' berhasil dibuka kuncinya di $tag."
      return 1
    fi
  fi
}

function lock_unlock_account() {
  local action="$1"
  read -rp "Masukkan nama akun: " target_user
  [[ -z "$target_user" ]] && { echo "❌ Nama akun tidak boleh kosong."; read -rp "Tekan Enter untuk kembali ke menu..."; return; }

  target_user_esc=$(printf '%s\n' "$target_user" | sed 's/[][\\/*.^$]/\\&/g')
  local changed=0
  local found=0
  local failed=0

  for proto in "${!PROTOCOL_TAGS[@]}"; do
    for tag in ${PROTOCOL_TAGS[$proto]}; do
      process_account_in_tag "$target_user" "$target_user_esc" "$proto" "$tag" "$action"
      ret=$?
      (( ret == 1 || ret == 2 )) && { changed=1; found=1; }
      (( ret == 3 )) && failed=1
    done
  done

  # Jangan bilang "tidak ditemukan" kalau sebenarnya gagal menyimpan backup.
  if (( failed == 1 )); then
    echo "❌ Sebagian akun '$target_user' gagal diproses (lihat pesan di atas)." >&2
  elif (( found == 0 )); then
    echo "❌ Akun '$target_user' tidak ditemukan di semua protokol."
  fi
  read -rp "Tekan Enter untuk kembali ke menu..."
}

CRON_FILE="/etc/cron.d/auto-lock"
MrZodoxVpython="/etc/xray/auto-locked.sh"

setup_dirs_and_files() {
  mkdir -p "$LOCKED_DATE_DIR" "$LOCKED_BACKUP_DIR" "$(dirname "$LOG_FILE")"
  touch "$LOG_FILE"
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
  echo "$3" > "$LOCKED_DATE_DIR/${1}_${2}.date"
}

save_backup_line() {
  echo "$3" > "$LOCKED_BACKUP_DIR/${1}_${2}.txt"
}

auto_lock_accounts() {
  local today_ts
  today_ts=$(date +%s)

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

              save_original_date "$username" "$tag" "$exp"
              save_backup_line "$username" "$tag" "$next_line"

              sed -i "${abs_line_num}s/[0-9]\{4\}-[0-9]\{2\}-[0-9]\{2\}\$/locked/" "$CONFIG_FILE"
              sed -i "$((abs_line_num + 1))s@\"password\"[[:space:]]*:[[:space:]]*\"[^\"]*\"@\"password\": \"locked\"@" "$CONFIG_FILE"

              log_action "LOCK" "$username" "$proto" "$tag"
              echo "✅ Akun '$username' (expired $exp) dikunci di $tag"
            fi
          fi
        done
      else
        # Prefix marker per protokol: vmess "###", vless "#&", ss "#$".
        # Dulu regex di-hardcode "^###" untuk SEMUA protokol non-trojan,
        # sehingga auto-lock tidak pernah mengenali akun vless/ss.
        local _prefix
        _prefix=$(account_marker_prefix "$proto")
        for i in "${!block_lines[@]}"; do
          line="${block_lines[i]}"
          read -r _p _u _d _rest <<< "$line"
          if [[ "$_p" == "$_prefix" && "$_u" =~ ^[a-zA-Z0-9_]+$ && "$_d" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
            username="$_u"
            exp="$_d"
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

              save_original_date "$username" "$tag" "$exp"
              save_backup_line "$username" "$tag" "$next_line"

              sed -i "${abs_line_num}d" "$CONFIG_FILE"
              sed -i "$((abs_line_num))i ##LOCK##" "$CONFIG_FILE"

              log_action "LOCK" "$username" "$proto" "$tag"
              echo "✅ Akun '$username' (expired $exp) dikunci di $tag"
            fi
          fi
        done
      fi
    done
  done
}

install_cronjob() {
  # Fail-closed: dulu `cat > "$CRON_FILE"` gagal (permission/disk penuh)
  # tapi script tetap mencetak "✅ Cron job terpasang."
  if ! touch /var/log/auto-lock.log 2>/dev/null; then
    echo "❌ Tidak bisa membuat /var/log/auto-lock.log"
    return 1
  fi
  echo "Memasang cron job auto-lock di ${CRON_FILE}"
  # PENTING: cron memanggil `--run`. Tanpa argumen, script membuka MENU
  # interaktif -> cron akan menggantung selamanya menunggu input.
  if ! cat > "$CRON_FILE" <<EOF
# Auto-lock Xray VPN accounts at midnight every day
0 0 * * * root /etc/xray/auto-locked.sh --run >> /var/log/auto-lock.log 2>&1
EOF
  then
    echo "❌ Gagal menulis ${CRON_FILE}"
    rm -f "$CRON_FILE" 2>/dev/null
    return 1
  fi
  chmod 644 "$CRON_FILE" || { echo "❌ Gagal chmod ${CRON_FILE}"; return 1; }
  echo "✅ Cron job terpasang."

  echo "Memasang script Benjamin.Wickman di /etc/xray/auto-locked.sh"
  if ! curl -fsSL --connect-timeout 10 --max-time 60 \
        -o /etc/xray/auto-locked.sh.tmp \
        https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/client/auto-locked.sh; then
    echo "❌ Gagal mengunduh auto-locked.sh"
    rm -f /etc/xray/auto-locked.sh.tmp
    return 1
fi
if [ ! -s /etc/xray/auto-locked.sh.tmp ] || head -c 200 /etc/xray/auto-locked.sh.tmp | grep -qiE '<!doctype|<html|404: not found'; then
    echo "❌ auto-locked.sh tidak valid"
    rm -f /etc/xray/auto-locked.sh.tmp
    return 1
fi
mv -f /etc/xray/auto-locked.sh.tmp /etc/xray/auto-locked.sh
chmod +x /etc/xray/auto-locked.sh
  echo "✅ Script autolocked by Benjamin.WickmanXMrZodoxVpython terpasang."

}

show_usage() {
  echo "Usage:"
  echo "  $0            --> menu interaktif"
  echo "  $0 --run      --> jalankan auto-lock sekarang (untuk cron)"
  echo "  $0 --install  --> setup direktori, file, dan pasang cron job"
}

# --- Dispatch CLI ---
# Dulu seluruh script terkurung di dalam `function auto_lock_install()`,
# sehingga blok ini tidak pernah dieksekusi: `--install` diabaikan dan
# menu opsi 4 memanggil fungsi yang sama -> rekursi tanpa akhir.
case "${1:-}" in
  --install)
    echo "=== Memulai instalasi auto-lock ==="
    setup_dirs_and_files
    install_cronjob || { echo "❌ Instalasi cron gagal."; exit 1; }
    echo "=== Instalasi selesai ==="
    exit 0
    ;;
  --run)
    setup_dirs_and_files
    auto_lock_accounts
    exit 0
    ;;
  --help|-h)
    show_usage
    exit 0
    ;;
  "")
    # Menu butuh direktori backup/log. Dulu mkdir ada di top-level; setelah
    # di-unwrap, jalur menu tidak pernah membuatnya -> save_backup_line gagal
    # diam-diam dan unlock tidak bisa memulihkan baris config.
    setup_dirs_and_files
    ;;
  *)
    echo "Argumen tidak dikenal: $1" >&2
    show_usage >&2
    exit 2
    ;;
esac

# --- Menu interaktif ---
while true; do
  clear
  echo "=== MENU KUNCI AKUN Xray VPN ==="
  echo "1. Lihat daftar akun yang dikunci"
  echo "2. Kunci akun"
  echo "3. Buka kunci akun"
  echo "4. Install auto-lock"
  echo "0. Keluar"
  read -rp "Pilih menu: " menu
  case $menu in
    1) clear; list_locked_accounts; read -rp "Tekan Enter untuk kembali ke menu...";;
    2) clear; lock_unlock_account "lock";;
    3) clear; lock_unlock_account "unlock";;
    4) clear
       echo "=== Memulai instalasi auto-lock ==="
       setup_dirs_and_files
       if install_cronjob; then
         echo "=== Instalasi selesai ==="
       else
         echo "❌ Instalasi gagal."
       fi
       read -rp "Tekan Enter untuk kembali ke menu..." ;;
    0) echo "Bye!"; exit 0;;
    *) echo "Pilihan tidak valid."; sleep 1;;
  esac
done
