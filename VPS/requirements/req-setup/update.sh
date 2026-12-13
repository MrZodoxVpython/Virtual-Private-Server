#!/bin/bash
#=================================================
#   INSTALLER /usr/bin/update  — patched 2026-12-13
#
#   Versi lama file ini menulis ulang /usr/bin/update
#   lewat heredoc berisi updater RUSAK:
#     - curl tanpa -f  -> 404 disimpan sebagai file "sukses"
#     - version gate   -> 5.0 == 5.0, selalu exit 0
#     - network error  -> REMOTE_VER="unknown" -> mass overwrite
#     - dua entry menulis ke /usr/bin/sshws
#     - tanpa backup / rollback
#
#   Versi ini menanam updater PATCHED secara self-contained:
#     1. tulis ke file sementara
#     2. verifikasi sha256 (fail-closed)
#     3. bash -n (fail-closed)
#     4. baru pasang ke /usr/bin/update + salinan kanonik
#
#   Kalau salah satu langkah gagal, /usr/bin/update TIDAK disentuh.
#=================================================

set -uo pipefail

CANON_DIR="/usr/local/lib/vps-update"
CANON="${CANON_DIR}/update.patched"
TARGET="/usr/bin/update"
SELF_INSTALL="/usr/bin/update.sh"

# sha256 dari isi updater patched (di bawah, di antara heredoc)
EXPECTED_SHA="7df7b1eb4d1166fdb1c0989509187bee456126821490ee2b9430c0e69d8e27e1"

red='\e[1;31m'; green='\e[0;32m'; yellow='\e[1;33m'; NC='\e[0m'

write_updater() {
  cat <<'VPS_UPDATE_EOF'
#!/bin/bash
#=================================================
#   UPDATE SCRIPT - VPS SETUP BY MrZodoxVpython
#   Patched 2026-12-13
#
#   Perbaikan dari versi asli:
#     1. curl -f  : 404/5xx TIDAK lagi ditulis sebagai file "sukses"
#     2. gagal ambil versi  => ABORT (fail-closed), bukan mass-overwrite
#     3. sinkronisasi berbasis sha256, bukan file "versi" yang tak pernah naik
#     4. target duplikat dihapus (sshws), entry 404 (menu-ssh) dibuang
#     5. backup otomatis + rollback.sh sebelum menimpa file
#     6. flag --check (dry-run) dan --force
#     7. file non-script / respons aneh ditolak sebelum dipasang
#=================================================

set -uo pipefail

red='\e[1;31m'; green='\e[0;32m'; yellow='\e[1;33m'; cyan='\e[1;36m'; NC='\e[0m'

GITHUB_USER="MrZodoxVpython"
GITHUB_REPO="Virtual-Private-Server"
GITHUB_BRANCH="main"
GITHUB_BASE="https://raw.githubusercontent.com/${GITHUB_USER}/${GITHUB_REPO}/${GITHUB_BRANCH}/VPS/requirements/req-setup"
# BUG LAMA: entry "tools/backup.sh" di bawah diresolusi terhadap GITHUB_BASE
# (= .../VPS/requirements/req-setup), padahal file itu ada di VPS/tools/.
# Akibatnya updater selalu 404 untuk ketiga script tools, dan `update` tidak
# pernah memperbarui backup/restore/uninstall.
# Sekarang entry boleh berawalan "VPSROOT:" untuk diresolusi terhadap VPS/.
GITHUB_BASE_VPS="https://raw.githubusercontent.com/${GITHUB_USER}/${GITHUB_REPO}/${GITHUB_BRANCH}/VPS"

LOCAL_VER="/opt/.ver"
BACKUP_ROOT="/root/backup-update"
TS="$(date +%Y%m%d-%H%M%S)"
BACKUP_DIR="${BACKUP_ROOT}/${TS}"

DRY_RUN=0
FORCE=0
for arg in "$@"; do
  case "$arg" in
    --check|--dry-run) DRY_RUN=1 ;;
    --force)           FORCE=1 ;;
    -h|--help)         echo "Usage: update [--check] [--force]"; exit 0 ;;
  esac
done

if [ "${EUID}" -ne 0 ]; then
  echo -e "${red}❌ Jalankan script ini sebagai root!${NC}"
  exit 1
fi

for bin in curl sha256sum; do
  command -v "$bin" >/dev/null 2>&1 || { echo -e "${red}❌ '$bin' tidak ada${NC}"; exit 1; }
done

WORK="$(mktemp -d /tmp/update.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

# remote_path|local_path  — urutan tetap, target unik
FILES=(
  "versi|/opt/.ver"
  "menu/menu.sh|/usr/bin/menu"
  "menu/ssh/m-sshovpn.sh|/usr/bin/m-sshovpn"
  "menu/xray/m-vmess.sh|/usr/bin/m-vmess"
  "menu/xray/m-vless.sh|/usr/bin/m-vless"
  "menu/xray/m-trojan.sh|/usr/bin/m-trojan"
  "menu/xray/m-ssws.sh|/usr/bin/m-ssws"
  "menu/system/m-system.sh|/usr/bin/m-system"
  "menu/system/bw.sh|/usr/bin/bw"
  "menu/system/tcp.sh|/usr/bin/tcp"
  "menu/system/m-dns.sh|/usr/bin/m-dns"
  "menu/system/auto-reboot.sh|/usr/bin/auto-reboot"
  "menu/system/restart.sh|/usr/bin/restart"
  "menu/system/certv2ray.sh|/usr/bin/certv2ray"
  "menu/system/add-host.sh|/usr/bin/add-host"
  "menu/system/speedtest-bin|/usr/bin/speedtest"
  "menu/system/xpnotnormal.sh|/usr/bin/xp"
  "menu/system/m-domain.sh|/usr/bin/m-domain"
  "menu/system/certv2rayforce.sh|/usr/bin/certv2rayforce"
  "menu/system/sshws.sh|/usr/bin/sshws"
  "menu/ssh/usernew.sh|/usr/bin/usernew"
  "menu/ssh/trial.sh|/usr/bin/trial"
  "menu/ssh/renew.sh|/usr/bin/renew"
  "menu/ssh/delete.sh|/usr/bin/delete"
  "menu/ssh/hapus.sh|/usr/bin/hapus"
  "menu/ssh/cek.sh|/usr/bin/cek"
  "menu/ssh/member.sh|/usr/bin/member"
  "menu/ssh/ceklim.sh|/usr/bin/ceklim"
  "menu/ssh/user-lock.sh|/usr/bin/user-lock"
  "menu/ssh/user-unlock.sh|/usr/bin/user-unlock"
  "menu/ssh/tendang.sh|/usr/bin/tendang"
  "menu/ssh/autokill.sh|/usr/bin/autokill"
  "xray/trojan/cek-tr.sh|/usr/bin/cek-tr"
  "xray/trojan/renew-tr.sh|/usr/bin/renew-tr"
  "xray/trojan/trialtrojan.sh|/usr/bin/trialtrojan"
  "xray/vless/cek-vless.sh|/usr/bin/cek-vless"
  "xray/vless/renew-vless.sh|/usr/bin/renew-vless"
  "xray/vless/trialvless.sh|/usr/bin/trialvless"
  "xray/vmess/cek-ws.sh|/usr/bin/cek-ws"
  "xray/vmess/renew-ws.sh|/usr/bin/renew-ws"
  "xray/vmess/trialvmess.sh|/usr/bin/trialvmess"
  "xray/shadowshocks/renew-ssws.sh|/usr/bin/renew-ssws"
  "xray/shadowshocks/trialssws.sh|/usr/bin/trialssws"
  "menu/system/tcp.sh|/usr/bin/m-tcp"
  "menu/service/clear-cache/clearcache.sh|/usr/bin/clearcache"
  "menu/service/check-service/running.sh|/usr/bin/running"
  "client/acc-control.sh|/etc/xray/auto-lock.sh"
  "client/auto-locked.sh|/etc/xray/auto-locked.sh"
  "client/backup.sh|/usr/bin/backup"
  "client/restore.sh|/usr/bin/restore"
  "webadmin.sh|/usr/bin/webadmin"
  "xray/vmess/add-ws.sh|/usr/bin/add-ws"
  "xray/vmess/del-ws.sh|/usr/bin/del-ws"
  "xray/vless/add-vless.sh|/usr/bin/add-vless"
  "xray/vless/del-vless.sh|/usr/bin/del-vless"
  "xray/trojan/add-tr.sh|/usr/bin/add-tr"
  "xray/trojan/del-tr.sh|/usr/bin/del-tr"
  "xray/shadowshocks/add-ssws.sh|/usr/bin/add-ssws"
  "xray/shadowshocks/del-ssws.sh|/usr/bin/del-ssws"
  # BUG LAMA: file websocket tidak ada di FILES, jadi `update` tidak pernah
  # memperbarui proxy WS maupun unit systemd-nya. Kalau proxy di server masih
  # versi Python 2 yang rusak, update tidak akan memperbaikinya.
  "sshws/ws-dropbear|/usr/local/bin/ws-dropbear"
  "sshws/ws-stunnel|/usr/local/bin/ws-stunnel"
  "sshws/service-wsdropbear|/etc/systemd/system/ws-dropbear.service"
  "sshws/ws-stunnel.service|/etc/systemd/system/ws-stunnel.service"
  # Helper lock config (dipakai add-*/del-*/renew-* agar tidak bentrok
  # dengan cron auto-lock).
  "lib/xray-lock.sh|/usr/local/lib/vps-update/xray-lock.sh"
  # Script tools (backup/restore/uninstall) juga tidak pernah ikut ter-update.
  "VPSROOT:tools/backup.sh|/usr/bin/backup-tools"
  "VPSROOT:tools/restore.sh|/usr/bin/restore-tools"
  "VPSROOT:tools/uninstall.sh|/usr/bin/uninstall-vps"
)

echo -e "${yellow}╔════════════════════════════════════════════════╗${NC}"
echo -e "${green}      🔄 UPDATE SCRIPT VPS SETUP${NC}"
echo -e "${yellow}╚════════════════════════════════════════════════╝${NC}"
echo ""

# ---------- 1. versi (fail-closed) ----------
echo -e "${yellow}[INFO] Mengambil versi dari GitHub...${NC}"
if ! curl -fsSL --retry 2 --retry-delay 2 --connect-timeout 10 --max-time 30 \
      -o "${WORK}/versi" "${GITHUB_BASE}/versi"; then
  echo -e "${red}❌ Gagal mengambil versi dari GitHub.${NC}"
  echo -e "${red}   Update DIBATALKAN (tidak ada file yang diubah).${NC}"
  exit 2
fi
REMOTE_VER="$(tr -d '[:space:]' < "${WORK}/versi")"
if [ -z "${REMOTE_VER}" ]; then
  echo -e "${red}❌ File versi dari GitHub kosong. Update DIBATALKAN.${NC}"
  exit 2
fi
LOCAL_VER_CONTENT="$(cat "${LOCAL_VER}" 2>/dev/null | tr -d '[:space:]')"
[ -z "${LOCAL_VER_CONTENT}" ] && LOCAL_VER_CONTENT="belum terinstall"

echo -e "${green}Versi lokal   :${NC} ${LOCAL_VER_CONTENT}"
echo -e "${green}Versi GitHub  :${NC} ${REMOTE_VER}"
if [ "${LOCAL_VER_CONTENT}" = "${REMOTE_VER}" ]; then
  echo -e "${cyan}ℹ  Nomor versi sama — tetap lanjut cek hash tiap file.${NC}"
else
  echo -e "${yellow}📦 Nomor versi berbeda.${NC}"
fi
echo ""

# ---------- 2. unduh + bandingkan ----------
echo -e "${yellow}[INFO] Membandingkan ${#FILES[@]} file dengan GitHub...${NC}"
echo ""

OK_LIST=(); DIFF_LIST=(); FAIL_LIST=(); SKIP_LIST=()
idx=0
for entry in "${FILES[@]}"; do
  remote="${entry%%|*}"
  target="${entry#*|}"
  idx=$((idx+1))
  tmp="${WORK}/f${idx}"

  # Entry berawalan "VPSROOT:" diresolusi terhadap VPS/, sisanya terhadap
  # req-setup/ (lihat catatan GITHUB_BASE_VPS di atas).
  case "$remote" in
    VPSROOT:*) remote_url="${GITHUB_BASE_VPS}/${remote#VPSROOT:}" ;;
    *)         remote_url="${GITHUB_BASE}/${remote}" ;;
  esac

  if ! curl -fsSL --retry 2 --retry-delay 1 --connect-timeout 10 --max-time 60 \
        -o "$tmp" "$remote_url"; then
    FAIL_LIST+=("${remote}|${target}")
    continue
  fi

  if [ ! -s "$tmp" ]; then
    FAIL_LIST+=("${remote}|${target}")
    continue
  fi

  # tolak respons error/HTML/JSON yang menyamar sebagai file.
  # curl -f sudah menangkap 4xx/5xx; ini jaring pengaman untuk halaman 200 non-file.
  # Script tanpa shebang, file berkomentar (#...), dan binary ELF tetap diterima.
  first="$(head -c 64 "$tmp" | tr -d '\0')"
  case "$first" in
    "404: Not Found"*|"<!DOCTYPE"*|"<!doctype"*|"<html"*|"<HTML"*|"<?xml"*|"{"*)
      SKIP_LIST+=("${remote}|${target}|respons bukan file (HTML/JSON/404)")
      continue
      ;;
  esac

  lsum="$(sha256sum "$target" 2>/dev/null | awk '{print $1}')"
  rsum="$(sha256sum "$tmp" | awk '{print $1}')"

  if [ -n "$lsum" ] && [ "$lsum" = "$rsum" ] && [ "$FORCE" -eq 0 ]; then
    OK_LIST+=("${remote}|${target}")
  else
    DIFF_LIST+=("${remote}|${target}|${tmp}")
  fi
done

printf "  %-6s %s\n" "SAMA" "${#OK_LIST[@]} file"
printf "  %-6s %s\n" "BEDA" "${#DIFF_LIST[@]} file"
printf "  %-6s %s\n" "GAGAL" "${#FAIL_LIST[@]} file"
printf "  %-6s %s\n" "SKIP" "${#SKIP_LIST[@]} file"
echo ""

if [ "${#DIFF_LIST[@]}" -gt 0 ]; then
  echo -e "${yellow}File yang akan diperbarui:${NC}"
  for d in "${DIFF_LIST[@]}"; do
    echo "  ~ ${d%%|*}"
  done
  echo ""
fi

if [ "${#FAIL_LIST[@]}" -gt 0 ]; then
  echo -e "${red}File yang GAGAL diunduh (tidak akan disentuh):${NC}"
  for f in "${FAIL_LIST[@]}"; do
    echo "  ✗ ${f%%|*}"
  done
  echo ""
fi

if [ "${#SKIP_LIST[@]}" -gt 0 ]; then
  echo -e "${yellow}File yang dilewati (validasi gagal):${NC}"
  for s in "${SKIP_LIST[@]}"; do
    echo "  ! ${s%%|*}  (${s##*|})"
  done
  echo ""
fi

if [ "${#DIFF_LIST[@]}" -eq 0 ]; then
  echo -e "${green}✅ Semua file sudah identik dengan GitHub. Tidak ada yang diubah.${NC}"
  exit 0
fi

if [ "$DRY_RUN" -eq 1 ]; then
  echo -e "${cyan}ℹ  Mode --check: tidak ada file yang ditulis.${NC}"
  exit 0
fi

# ---------- 3. backup + pasang ----------
mkdir -p "$BACKUP_DIR" || { echo -e "${red}❌ Gagal membuat folder backup${NC}"; exit 3; }
# Retensi: simpan 14 backup terakhir saja, agar /root tidak penuh.
if [ -d "$BACKUP_ROOT" ]; then
  find "$BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d -mtime +14 \
    -exec rm -rf {} + 2>/dev/null || true
fi
: > "${BACKUP_DIR}/rollback.sh"
{
  echo '#!/bin/bash'
  echo '# Rollback otomatis dibuat oleh update pada '"$TS"
  echo 'set -e'
} >> "${BACKUP_DIR}/rollback.sh"

installed=0
for d in "${DIFF_LIST[@]}"; do
  remote="${d%%|*}"
  rest="${d#*|}"
  target="${rest%%|*}"
  tmp="${rest#*|}"

  if [ -e "$target" ]; then
    bdir="${BACKUP_DIR}$(dirname "$target")"
    mkdir -p "$bdir"
    cp -a "$target" "${bdir}/" || { echo -e "${red}✗ backup gagal: $target${NC}"; continue; }
    echo "cp -a '${bdir}/$(basename "$target")' '$target'" >> "${BACKUP_DIR}/rollback.sh"
  else
    echo "rm -f '$target'" >> "${BACKUP_DIR}/rollback.sh"
  fi

  # pastikan direktori target ada (mis. /etc/xray untuk auto-lock.sh)
  mkdir -p "$(dirname "$target")" 2>/dev/null || true
  # /etc/xray menyimpan private key Xray, token, dan file lock berisi
  # password akun. Jangan biarkan 0755 (default mkdir).
  # PENTING: jangan 700. xray.service berjalan sebagai User=www-data dan
  # harus bisa menembus /etc/xray untuk membaca config.json + xray.crt/key.
  # 700 root:root membuat Xray MATI setelah update.
  if [ "$(dirname "$target")" = "/etc/xray" ]; then
    chmod 750 /etc/xray 2>/dev/null || true
    if getent group www-data >/dev/null 2>&1; then
      chgrp www-data /etc/xray 2>/dev/null || true
    fi
  fi

  # BUG LAMA: semua target dipasang dengan mode 755. Unit systemd
  # (/etc/systemd/system/*.service) jadi executable, padahal systemd
  # memperingatkan "marked executable" dan sebagian versi menolaknya.
  # Script proxy dan menu tetap harus 755.
  case "$target" in
    /etc/systemd/system/*.service) mode=644 ;;
    *)                             mode=755 ;;
  esac

  if install -m "$mode" "$tmp" "$target"; then
    echo -e "${green}✅ ${remote} -> ${target}${NC}"
    installed=$((installed+1))
    # Unit systemd baru/timpa belum dikenal systemd sampai daemon-reload.
    case "$target" in
      /etc/systemd/system/*.service) UNIT_CHANGED=1 ;;
    esac
  else
    echo -e "${red}❌ gagal memasang ${target}${NC}"
  fi
done
chmod +x "${BACKUP_DIR}/rollback.sh"

# BUG LAMA: tidak ada daemon-reload setelah unit systemd ditimpa, jadi
# `systemctl restart` di bawah tetap memakai definisi unit yang lama.
if [ "${UNIT_CHANGED:-0}" -eq 1 ]; then
  systemctl daemon-reload >/dev/null 2>&1 \
    && echo -e "${green}✅ systemd daemon-reload${NC}" \
    || echo -e "${yellow}⚠️  daemon-reload gagal${NC}"
fi

# ---------- 4. versi baru ----------
if [ -f "${WORK}/versi" ]; then
  install -m 644 "${WORK}/versi" "${LOCAL_VER}" 2>/dev/null || true
fi

# ---------- 4b. self-update: updater memperbarui dirinya sendiri ----------
# BUG: /usr/bin/update TIDAK pernah ada di FILES, jadi updater tidak pernah
# memperbarui dirinya. VPS yang masih memakai versi lama (mis. 45 entry)
# akan SELAMANYA melewatkan file yang ditambahkan belakangan (auto-lock.sh,
# auto-locked.sh, add-*, del-*, backup, restore, running, webadmin, ...)
# karena daftar FILES-nya ikut versi lama. Perbaikannya harus dua tahap:
# tahap ini memasang updater baru, lalu user menjalankan `update` sekali lagi.
SELF_URL="https://raw.githubusercontent.com/${GITHUB_USER}/${GITHUB_REPO}/${GITHUB_BRANCH}/VPS/update.sh"
SELF_TARGET="/usr/bin/update"
SELF_PENDING=0

if curl -fsSL --retry 2 --retry-delay 1 --connect-timeout 10 --max-time 60 \
     -o "${WORK}/self" "$SELF_URL" 2>/dev/null && [ -s "${WORK}/self" ]; then
  if head -c 64 "${WORK}/self" | grep -q '^#!/bin/bash' \
     && bash -n "${WORK}/self" 2>/dev/null; then
    self_remote="$(sha256sum "${WORK}/self" | awk '{print $1}')"
    self_local="$(sha256sum "$SELF_TARGET" 2>/dev/null | awk '{print $1}')"
    if [ "$self_remote" != "$self_local" ]; then
      SELF_PENDING=1
    fi
  else
    echo -e "${yellow}⚠️  Updater dari GitHub tidak valid — /usr/bin/update tidak diubah.${NC}"
  fi
fi

# ---------- 5. restart layanan ----------
echo ""
echo -e "${yellow}🔄 Merestart layanan...${NC}"
systemctl restart nginx 2>/dev/null && echo -e "${green}✅ Nginx${NC}" || echo -e "${red}⚠️  Nginx gagal restart${NC}"
systemctl restart xray  2>/dev/null && echo -e "${green}✅ Xray${NC}"  || echo -e "${red}⚠️  Xray gagal restart${NC}"

# Pasang updater baru paling akhir, setelah semua file lain selesai.
# `mv` = atomic rename, aman walau file ini sedang dieksekusi oleh bash.
if [ "$SELF_PENDING" -eq 1 ]; then
  if install -m 755 "${WORK}/self" "${WORK}/update.new" \
     && mv -f "${WORK}/update.new" "$SELF_TARGET"; then
    echo ""
    echo -e "${cyan}╔════════════════════════════════════════════════╗${NC}"
    echo -e "${cyan}      ℹ  UPDATER DIPERBARUI${NC}"
    echo -e "${cyan}╚════════════════════════════════════════════════╝${NC}"
    echo -e "${yellow}   Daftar file di updater lama belum lengkap, jadi sebagian${NC}"
    echo -e "${yellow}   file belum ikut terbarui. Jalankan sekali lagi:${NC}"
    echo ""
    echo -e "${green}       update${NC}"
    echo ""
  else
    echo -e "${red}❌ Gagal memperbarui /usr/bin/update${NC}"
  fi
fi

echo ""
echo -e "${green}╔════════════════════════════════════════════════╗${NC}"
echo -e "${green}      ✅ UPDATE SELESAI — ${installed} file diperbarui${NC}"
echo -e "${yellow}      Backup: ${BACKUP_DIR}${NC}"
echo -e "${yellow}      Rollback: bash ${BACKUP_DIR}/rollback.sh${NC}"
echo -e "${green}╚════════════════════════════════════════════════╝${NC}"
echo ""

if [ -t 0 ]; then
  read -n 1 -s -r -p "Tekan tombol apa saja untuk kembali ke menu..."
  echo ""
  menu 2>/dev/null || exit 0
fi
VPS_UPDATE_EOF
}

_vps_install_update() {
  if [ "${EUID}" -ne 0 ]; then
    echo -e "${red}❌ Jalankan sebagai root.${NC}"
    return 1
  fi

  local tmp actual
  tmp="$(mktemp /tmp/vps-update.XXXXXX)" || {
    echo -e "${red}❌ Gagal membuat file sementara.${NC}"
    return 1
  }

  if ! write_updater > "$tmp"; then
    echo -e "${red}❌ Gagal menulis updater ke file sementara.${NC}"
    rm -f "$tmp"
    return 1
  fi

  actual="$(sha256sum "$tmp" | awk '{print $1}')"
  if [ "$actual" != "$EXPECTED_SHA" ]; then
    echo -e "${red}❌ Checksum isi installer tidak cocok — $TARGET TIDAK diubah.${NC}"
    echo "   harap : $EXPECTED_SHA"
    echo "   aktual: $actual"
    rm -f "$tmp"
    return 3
  fi

  if ! bash -n "$tmp" 2>/dev/null; then
    echo -e "${red}❌ Syntax error di updater — $TARGET TIDAK diubah.${NC}"
    rm -f "$tmp"
    return 4
  fi

  mkdir -p "$CANON_DIR" || {
    echo -e "${red}❌ Gagal membuat $CANON_DIR — $TARGET TIDAK diubah.${NC}"
    rm -f "$tmp"
    return 5
  }

  if ! install -m 755 "$tmp" "$TARGET"; then
    echo -e "${red}❌ Gagal memasang $TARGET${NC}"
    rm -f "$tmp"
    return 5
  fi

  install -m 755 "$tmp" "$CANON" 2>/dev/null || \
    echo -e "${yellow}⚠️  Gagal menulis salinan kanonik $CANON${NC}"

  rm -f "$tmp"

  # Simpan installer ini juga, biar pemanggilan berikutnya konsisten
  if [ -f "$0" ]; then
    install -m 755 "$0" "$SELF_INSTALL" 2>/dev/null || true
  fi

  echo -e "${green}✅ $TARGET dipasang dari versi patched${NC}"
  sha256sum "$TARGET" "$CANON" 2>/dev/null
  return 0
}

# Bisa dijalankan langsung maupun di-source
if [ "${BASH_SOURCE[0]:-$0}" = "$0" ]; then
  _vps_install_update
  exit $?
fi
_vps_install_update
