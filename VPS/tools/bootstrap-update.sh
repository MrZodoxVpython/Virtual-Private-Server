#!/bin/bash
#=================================================
#   BOOTSTRAP UPDATER — VPS SETUP BY MrZodoxVpython
#
#   KENAPA FILE INI ADA
#   /usr/bin/update versi lama TIDAK punya kode self-update, jadi ia
#   tidak akan pernah memasang versi baru sendiri. VPS yang terpasang
#   versi lama akan selalu melaporkan "Membandingkan 45 file" dan
#   melewatkan file yang ditambahkan belakangan (auto-lock.sh,
#   auto-locked.sh, add-*, del-*, backup, restore, running, webadmin).
#
#   Script ini memutus lingkaran itu: memasang /usr/bin/update versi
#   baru secara langsung, terverifikasi, tanpa menyentuh file lain.
#   Setelah ini `update` berjalan normal dan mendaftar 59 file.
#
#   Pemakaian:
#     bash bootstrap-update.sh           # pasang updater terbaru
#     bash bootstrap-update.sh --check   # hanya cek, tidak menulis
#=================================================

set -uo pipefail

red='\e[1;31m'; green='\e[0;32m'; yellow='\e[1;33m'; cyan='\e[1;36m'; NC='\e[0m'

GITHUB_USER="MrZodoxVpython"
GITHUB_REPO="Virtual-Private-Server"
GITHUB_BRANCH="main"
SELF_URL="https://raw.githubusercontent.com/${GITHUB_USER}/${GITHUB_REPO}/${GITHUB_BRANCH}/VPS/update.sh"
TARGET="/usr/bin/update"
CANON_DIR="/usr/local/lib/vps-update"
CANON="${CANON_DIR}/update.patched"

DRY_RUN=0
for arg in "$@"; do
  case "$arg" in
    --check|--dry-run) DRY_RUN=1 ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) echo "Argumen tidak dikenal: $arg" >&2; exit 2 ;;
  esac
done

if [ "${EUID}" -ne 0 ]; then
  echo -e "${red}❌ Jalankan sebagai root.${NC}"
  exit 1
fi

for bin in curl sha256sum; do
  command -v "$bin" >/dev/null 2>&1 || { echo -e "${red}❌ '$bin' tidak ada${NC}"; exit 1; }
done

WORK="$(mktemp -d /tmp/bootstrap.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

echo -e "${yellow}╔════════════════════════════════════════════════╗${NC}"
echo -e "${green}      🔧 BOOTSTRAP UPDATER${NC}"
echo -e "${yellow}╚════════════════════════════════════════════════╝${NC}"
echo ""

# ---------- 1. unduh ----------
echo -e "${yellow}[1/5] Mengunduh updater dari GitHub...${NC}"
if ! curl -fsSL --retry 3 --retry-delay 2 --connect-timeout 10 --max-time 60 \
      -o "${WORK}/update" "$SELF_URL"; then
  echo -e "${red}❌ Gagal mengunduh ${SELF_URL}${NC}"
  echo -e "${red}   Tidak ada yang diubah.${NC}"
  exit 2
fi
if [ ! -s "${WORK}/update" ]; then
  echo -e "${red}❌ File yang diunduh kosong. Tidak ada yang diubah.${NC}"
  exit 2
fi
echo -e "${green}    ✅ $(wc -c < "${WORK}/update") byte${NC}"

# ---------- 2. validasi isi ----------
echo -e "${yellow}[2/5] Memvalidasi isi...${NC}"
first="$(head -c 64 "${WORK}/update")"
case "$first" in
  "404: Not Found"*|"<!DOCTYPE"*|"<!doctype"*|"<html"*|"<HTML"*|"<?xml"*|"{"*)
    echo -e "${red}❌ Respons bukan script (HTML/JSON/404). Tidak ada yang diubah.${NC}"
    exit 3
    ;;
esac
if ! head -1 "${WORK}/update" | grep -q '^#!/bin/bash'; then
  echo -e "${red}❌ Shebang bukan #!/bin/bash. Tidak ada yang diubah.${NC}"
  exit 3
fi
if ! bash -n "${WORK}/update" 2>/dev/null; then
  echo -e "${red}❌ Syntax error. Tidak ada yang diubah.${NC}"
  exit 3
fi
# penanda bahwa ini benar-benar updater yang kita harapkan
if ! grep -q 'GITHUB_BASE=' "${WORK}/update" \
   || ! grep -q 'DIFF_LIST' "${WORK}/update"; then
  echo -e "${red}❌ Isi tidak mirip updater VPS. Tidak ada yang diubah.${NC}"
  exit 3
fi
NEW_ENTRIES="$(grep -cE '^[[:space:]]+"[^"]+\|/' "${WORK}/update" 2>/dev/null)"
NEW_ENTRIES="${NEW_ENTRIES:-0}"
echo -e "${green}    ✅ script valid, ${NEW_ENTRIES} entry file${NC}"

# ---------- 3. bandingkan ----------
echo -e "${yellow}[3/5] Membandingkan dengan yang terpasang...${NC}"
NEW_SHA="$(sha256sum "${WORK}/update" | awk '{print $1}')"
OLD_SHA="$(sha256sum "$TARGET" 2>/dev/null | awk '{print $1}')"
# BUG LAMA: `grep -c ... || echo 0`. grep -c mencetak "0" LALU keluar
# dengan status 1 saat tidak ada yang cocok, sehingga `|| echo 0` menambah
# "0" kedua -> variabel berisi "0\n0" -> `[ "$FINAL_ENTRIES" -gt "$OLD_ENTRIES" ]`
# gagal dengan "integer expression expected" di akhir script.
OLD_ENTRIES="$(grep -cE '^[[:space:]]+"[^"]+\|/' "$TARGET" 2>/dev/null)"
OLD_ENTRIES="${OLD_ENTRIES:-0}"
echo -e "    terpasang : ${OLD_SHA:-<tidak ada>} (${OLD_ENTRIES} entry)"
echo -e "    GitHub    : ${NEW_SHA} (${NEW_ENTRIES} entry)"

if [ -n "$OLD_SHA" ] && [ "$OLD_SHA" = "$NEW_SHA" ]; then
  echo -e "${green}    ✅ Updater sudah versi terbaru. Tidak ada yang diubah.${NC}"
  exit 0
fi

if [ "$DRY_RUN" -eq 1 ]; then
  echo -e "${cyan}ℹ  Mode --check: tidak ada file yang ditulis.${NC}"
  exit 0
fi

# ---------- 4. backup + pasang ----------
echo -e "${yellow}[4/5] Memasang...${NC}"
TS="$(date +%Y%m%d-%H%M%S)"
BK="/root/backup-update/${TS}-bootstrap"
if [ -e "$TARGET" ]; then
  mkdir -p "$BK" || { echo -e "${red}❌ Gagal membuat backup. Dibatalkan.${NC}"; exit 4; }
  if ! cp -a "$TARGET" "${BK}/update"; then
    echo -e "${red}❌ Backup gagal. Dibatalkan — ${TARGET} tidak diubah.${NC}"
    exit 4
  fi
  echo -e "${green}    ✅ backup: ${BK}/update${NC}"
fi

# mv = atomic rename; aman walau ada proses lain yang sedang membaca
if ! install -m 755 "${WORK}/update" "${WORK}/update.new"; then
  echo -e "${red}❌ Gagal menyiapkan file baru.${NC}"
  exit 5
fi
if ! mv -f "${WORK}/update.new" "$TARGET"; then
  echo -e "${red}❌ Gagal memasang ${TARGET}${NC}"
  exit 5
fi
echo -e "${green}    ✅ ${TARGET} diperbarui${NC}"

mkdir -p "$CANON_DIR" 2>/dev/null && \
  install -m 755 "$TARGET" "$CANON" 2>/dev/null && \
  echo -e "${green}    ✅ salinan kanonik: ${CANON}${NC}" || \
  echo -e "${yellow}    ⚠️  gagal menulis salinan kanonik (tidak fatal)${NC}"

# ---------- 5. verifikasi ----------
echo -e "${yellow}[5/5] Verifikasi...${NC}"
FINAL_SHA="$(sha256sum "$TARGET" | awk '{print $1}')"
FINAL_ENTRIES="$(grep -cE '^[[:space:]]+"[^"]+\|/' "$TARGET" 2>/dev/null)"
FINAL_ENTRIES="${FINAL_ENTRIES:-0}"
if [ "$FINAL_SHA" != "$NEW_SHA" ]; then
  echo -e "${red}❌ Checksum setelah pasang tidak cocok!${NC}"
  [ -e "${BK}/update" ] && echo -e "${yellow}   Rollback: cp -a '${BK}/update' '$TARGET'${NC}"
  exit 6
fi
echo -e "${green}    ✅ checksum cocok, ${FINAL_ENTRIES} entry${NC}"

echo ""
echo -e "${green}╔════════════════════════════════════════════════╗${NC}"
echo -e "${green}      ✅ BOOTSTRAP SELESAI${NC}"
echo -e "${yellow}╚════════════════════════════════════════════════╝${NC}"
echo ""
if [ "$FINAL_ENTRIES" -gt "$OLD_ENTRIES" ]; then
  echo -e "${yellow}   Daftar file naik dari ${OLD_ENTRIES} ke ${FINAL_ENTRIES}.${NC}"
  echo -e "${yellow}   Sekarang jalankan:${NC}"
  echo ""
  echo -e "${green}       update${NC}"
  echo ""
  echo -e "${yellow}   untuk memasang file yang sebelumnya terlewat.${NC}"
else
  echo -e "${green}   Jalankan 'update' bila ingin menyegarkan file lain.${NC}"
fi
echo ""
