#!/bin/bash
#=================================================
#   CEK & PULIHKAN CONFIG XRAY — VPS SETUP BY MrZodoxVpython
#
#   KENAPA FILE INI ADA
#   auto-locked.sh versi lama punya bug offset: ia mengganti baris MARKER
#   ("### user tanggal") dengan "##LOCK##", bukan baris config di bawahnya.
#   Akibatnya username HILANG dari config dan akun tidak bisa di-unlock
#   lewat menu, karena menu mencari marker yang sudah tidak ada.
#
#   PENTING: config ini BUKAN JSON valid — ia memuat baris komentar '#'
#   di dalam objek. Xray menerimanya (diuji: exit 0), tapi `jq` dan
#   parser JSON biasa MENOLAK. Karena itu pemeriksaan di sini STRUKTURAL
#   (berbasis baris), bukan berbasis JSON. Config yang rusak pun tetap
#   lolos `xray -test`, jadi service tidak pernah memberi alarm.
#
#   Format BENAR (tidak rusak):
#       #vmess
#       ### pimes 2222-01-01      <- marker utuh
#       ##LOCK##                  <- baris config diganti ini
#
#   Format RUSAK (korban bug lama):
#       #vmess
#       ##LOCK##                  <- marker hilang, username tidak diketahui
#       },{"id": "pimes",...      <- baris config masih utuh (yatim)
#
#   Pemakaian:
#     cek-config-xray.sh              # periksa saja
#     cek-config-xray.sh --fix        # pulihkan yang bisa dipulihkan
#     cek-config-xray.sh --fix --yes  # tanpa konfirmasi
#=================================================

set -uo pipefail

red='\e[1;31m'; green='\e[0;32m'; yellow='\e[1;33m'; cyan='\e[1;36m'; NC='\e[0m'

CONFIG="${CONFIG:-/etc/xray/config.json}"
LOCKED_BACKUP_DIR="${LOCKED_BACKUP_DIR:-/etc/xray/locked_backup}"
LOCKED_DATE_DIR="${LOCKED_DATE_DIR:-/etc/xray/locked_dates}"
BACKUP_ROOT="${BACKUP_ROOT:-/root/backup-xray-config}"
LOG_FILE="${LOG_FILE:-/var/log/xray/akuncontrol.log}"

DO_FIX=0
ASSUME_YES=0
for arg in "$@"; do
  case "$arg" in
    --fix)  DO_FIX=1 ;;
    --yes|-y) ASSUME_YES=1 ;;
    -h|--help) sed -n '2,32p' "$0"; exit 0 ;;
    *) echo "Argumen tidak dikenal: $arg" >&2; exit 2 ;;
  esac
done

if [ ! -f "$CONFIG" ]; then
  echo -e "${red}❌ Config tidak ditemukan: $CONFIG${NC}"
  exit 1
fi

echo -e "${yellow}╔════════════════════════════════════════════════╗${NC}"
echo -e "${green}   🔍 CEK CONFIG XRAY${NC}"
echo -e "${yellow}╚════════════════════════════════════════════════╝${NC}"
echo ""

BROKEN=0; HEALTHY=0; FIXABLE=0; UNFIXABLE=0
declare -a FIX_PLAN=()

mapfile -t LINES < "$CONFIG"

is_tag() { [[ "$1" =~ ^#[a-z0-9]+$ ]]; }

for ((i=0; i<${#LINES[@]}; i++)); do
  line="${LINES[i]}"

  # ---------- format RUSAK: ##LOCK## tepat setelah tag ----------
  if [[ "$line" == "##LOCK##" ]] && (( i > 0 )) && is_tag "${LINES[i-1]}"; then
    BROKEN=$((BROKEN+1))
    tag="${LINES[i-1]}"
    tagkey="${tag#\#}"          # nama file backup memakai tag tanpa '#' 
    echo -e "${red}▸ RUSAK${NC} baris $((i+1)) — tag ${green}${tag}${NC}, marker hilang"

    # Cari baris config yatim di bawahnya
    orphan=""; orphan_ln=0
    for ((k=i+1; k<${#LINES[@]} && k<i+8; k++)); do
      is_tag "${LINES[k]}" && break
      if [[ "${LINES[k]}" =~ ^\},\{ ]] || [[ "${LINES[k]}" =~ ^\{ ]]; then
        orphan="${LINES[k]}"; orphan_ln=$((k+1)); break
      fi
    done

    if [ -n "$orphan" ]; then
      echo -e "   sisa config (baris ${orphan_ln}): ${cyan}${orphan:0:70}${NC}"
      guess=""
      if [[ "$orphan" =~ \"email\"[[:space:]]*:[[:space:]]*\"([^\"]+)\" ]]; then
        guess="${BASH_REMATCH[1]}"
      elif [[ "$orphan" =~ \"password\"[[:space:]]*:[[:space:]]*\"([^\"]+)\" ]]; then
        guess="${BASH_REMATCH[1]}"
      elif [[ "$orphan" =~ \"id\"[[:space:]]*:[[:space:]]*\"([^\"]+)\" ]]; then
        guess="${BASH_REMATCH[1]}"
      fi
      if [ -n "$guess" ]; then
        echo -e "   username tertebak: ${green}${guess}${NC}"
        bf=""
        for cand in "${guess}_${tagkey}" "${guess}_${tag}" "${guess}_#${tagkey}"; do
          [ -z "$bf" ] && [ -s "${LOCKED_BACKUP_DIR}/${cand}.txt" ] && bf="${LOCKED_BACKUP_DIR}/${cand}.txt"
        done
        [ -n "$bf" ] && echo -e "   ${green}✅ backup tersedia${NC} (${bf##*/})" \
                    || echo -e "   ${yellow}⚠️  tanpa backup${NC} — pulih dari sisa config"
        FIXABLE=$((FIXABLE+1))
        FIX_PLAN+=("${i}|${tag}|${tagkey}|${guess}|${orphan}|${orphan_ln}")
      else
        echo -e "   ${red}❌ username tidak bisa ditebak${NC} — buat ulang manual"
        UNFIXABLE=$((UNFIXABLE+1))
      fi
    else
      echo -e "   ${red}❌ tidak ada sisa config${NC} — akun hilang total, buat ulang manual"
      UNFIXABLE=$((UNFIXABLE+1))
    fi
    continue
  fi

  # ---------- format BENAR ----------
  if [[ "$line" =~ ^(###|#\&|#\$)[[:space:]]+([a-zA-Z0-9_.-]+)[[:space:]]+([0-9]{4}-[0-9]{2}-[0-9]{2})$ ]]; then
    if (( i+1 < ${#LINES[@]} )) && [[ "${LINES[i+1]}" == "##LOCK##" ]]; then
      HEALTHY=$((HEALTHY+1))
    fi
  fi
  if [[ "$line" =~ ^#\![[:space:]]+([a-zA-Z0-9_.-]+)[[:space:]]+locked ]]; then
    HEALTHY=$((HEALTHY+1))
  fi
done

echo ""
echo -e "${cyan}─── RINGKASAN ───${NC}"
echo -e "  terkunci format benar : ${green}${HEALTHY}${NC}"
echo -e "  terkunci format RUSAK : ${red}${BROKEN}${NC}"
echo -e "  bisa dipulihkan       : ${green}${FIXABLE}${NC}"
echo -e "  tidak bisa dipulihkan : ${red}${UNFIXABLE}${NC}"
echo ""

if [ "$BROKEN" -eq 0 ]; then
  echo -e "${green}✅ Tidak ada kerusakan. Config bersih.${NC}"
  exit 0
fi

if [ "$DO_FIX" -eq 0 ]; then
  echo -e "${yellow}Jalankan dengan --fix untuk memulihkan.${NC}"
  exit 0
fi

if [ "${#FIX_PLAN[@]}" -eq 0 ]; then
  echo -e "${red}Tidak ada yang bisa dipulihkan otomatis.${NC}"
  exit 1
fi

if [ "$ASSUME_YES" -eq 0 ]; then
  if [ ! -t 0 ]; then
    echo -e "${red}Mode non-interaktif — tambahkan --yes.${NC}"
    exit 1
  fi
  echo -e "${yellow}Akan memulihkan ${#FIX_PLAN[@]} akun. Config di-backup dulu.${NC}"
  read -r -p "Lanjutkan? [y/N] " ans
  [[ "$ans" =~ ^[yY]$ ]] || { echo "Dibatalkan."; exit 0; }
fi

TS="$(date +%Y%m%d-%H%M%S)"
BK="${BACKUP_ROOT}/${TS}"
mkdir -p "$BK" || { echo -e "${red}❌ Gagal membuat backup. Dibatalkan.${NC}"; exit 1; }
cp -a "$CONFIG" "${BK}/config.json" || {
  echo -e "${red}❌ Backup gagal. Config TIDAK diubah.${NC}"; exit 1;
}
echo -e "${green}✅ Backup: ${BK}/config.json${NC}"
echo ""

# Proses dari baris TERBESAR ke terkecil agar nomor baris tidak bergeser.
fixed=0
while IFS= read -r entry; do
  [ -z "$entry" ] && continue
  IFS='|' read -r lock_idx tag tagkey user orphan orphan_ln <<< "$entry"

  # Nama file bisa user_vmess.txt (tag tanpa '#') atau user_#vmess.txt
  # tergantung versi script yang menulisnya. Cari keduanya.
  bf=""; df=""
  for cand in "${user}_${tagkey}" "${user}_${tag}" "${user}_#${tagkey}"; do
    [ -z "$bf" ] && [ -s "${LOCKED_BACKUP_DIR}/${cand}.txt" ] && bf="${LOCKED_BACKUP_DIR}/${cand}.txt"
    [ -z "$df" ] && [ -s "${LOCKED_DATE_DIR}/${cand}.date" ] && df="${LOCKED_DATE_DIR}/${cand}.date"
  done

  exp=""
  [ -n "$df" ] && exp="$(tr -d '[:space:]' < "$df")"
  # tanggal dari log bila file .date tidak ada
  if [ -z "$exp" ] && [ -s "$LOG_FILE" ]; then
    exp="$(grep -F "[$tagkey] $user" "$LOG_FILE" 2>/dev/null | tail -1 \
           | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' | head -1)"
  fi
  if [ -z "$exp" ] && [[ "$orphan" =~ ([0-9]{4}-[0-9]{2}-[0-9]{2}) ]]; then
    exp="${BASH_REMATCH[1]}"
  fi
  [ -z "$exp" ] && exp="$(date +%Y-%m-%d)"

  # File backup seharusnya berisi BARIS CONFIG (},{"id":...), bukan marker.
  # Kalau isinya marker (### / #& / #! / #$), abaikan — pakai sisa config.
  cfg=""
  if [ -s "$bf" ]; then
    cfg="$(cat "$bf")"
    case "$cfg" in
      "### "*|"#& "*|"#! "*|"#$ "*) cfg="" ;;
    esac
  fi
  [ -z "$cfg" ] && cfg="$orphan"
  if [ -z "$cfg" ]; then
    echo -e "${red}✗ ${user} (${tag}): tidak ada data config${NC}"
    continue
  fi

  # Urutan penting: "vmess" mengandung "ss", jadi cek vmess lebih dulu.
  case "$tag" in
    *vmess*)  mprefix="###" ;;
    *trojan*) mprefix="#!" ;;
    *vless*)  mprefix="#&" ;;
    *ss*)     mprefix="#$" ;;
    *)        mprefix="###" ;;
  esac
  marker="${mprefix} ${user} ${exp}"

  tmpf="$(mktemp)" || continue
  # ganti ##LOCK## (baris lock_idx) dengan marker + baris config
  awk -v ln="$((lock_idx+1))" -v marker="$marker" -v cfg="$cfg" '
    NR==ln { print marker; print cfg; next }
    { print }
  ' "$CONFIG" > "$tmpf"

  # hapus baris config yatim; setelah penyisipan 1 baris, posisinya +1
  if [ -n "$orphan" ] && [ "$orphan_ln" -gt 0 ]; then
    adj=$((orphan_ln + 1))
    awk -v ln="$adj" 'NR!=ln' "$tmpf" > "${tmpf}.2" && mv "${tmpf}.2" "$tmpf"
  fi

  # mktemp membuat file 0600 root:root. Samakan mode/owner dengan config asli
  # sebelum di-mv, supaya xray (User=www-data) tetap bisa membacanya.
  chmod --reference="$CONFIG" "$tmpf" 2>/dev/null || chmod 644 "$tmpf"
  chown --reference="$CONFIG" "$tmpf" 2>/dev/null || true

  if mv -f "$tmpf" "$CONFIG"; then
    echo -e "${green}✅ ${user} (${tag}) dipulihkan — expired ${exp}${NC}"
    fixed=$((fixed+1))
    # nomor baris bergeser; muat ulang
    mapfile -t LINES < "$CONFIG"
  else
    echo -e "${red}✗ gagal menulis config untuk ${user}${NC}"
    rm -f "$tmpf"
  fi
done < <(printf '%s\n' "${FIX_PLAN[@]}" | sort -t'|' -k1,1 -rn)

echo ""
echo -e "${cyan}─── HASIL ───${NC}"
echo -e "  dipulihkan: ${green}${fixed}${NC}"

# Validasi dengan xray bila tersedia (jq TIDAK dipakai: config ini bukan JSON valid)
# CATATAN: klaim lama "exit 23 walau config VALID" TIDAK BENAR. Diuji pada
# Xray 25.9.11: config berkomentar yang sehat -> exit 0, config rusak ->
# exit 23. Jadi exit code dipakai sebagai penentu utama, dan deteksi teks
# hanya sebagai cadangan untuk versi xray lain yang berperilaku beda.
if command -v xray >/dev/null 2>&1; then
  xout="$(xray run -test -config "$CONFIG" 2>&1)"
  xrc=$?
  xbad=0
  [ "$xrc" -ne 0 ] && xbad=1
  printf '%s' "$xout" | grep -qi 'failed to load\|failed to decode\|invalid character' && xbad=1
  if [ "$xbad" -eq 1 ]; then
    echo -e "  xray -test: ${red}❌ GAGAL (exit ${xrc}) — kembalikan backup!${NC}"
    printf '%s\n' "$xout" | grep -i 'failed\|invalid' | head -3 | sed 's/^/    /'
    echo -e "${yellow}  cp -a '${BK}/config.json' '$CONFIG'${NC}"
    exit 1
  else
    echo -e "  xray -test: ${green}✅ lolos (exit ${xrc})${NC}"
  fi
fi

echo ""
echo -e "${yellow}Rollback: cp -a '${BK}/config.json' '$CONFIG'${NC}"
echo -e "${yellow}Lalu    : systemctl restart xray${NC}"
echo ""
