#!/bin/bash
#+==============+
# BENJAMINWICKMAN
# MRZODOXVPYTHON
# TOKOMARD-DEVVV
#+==============+

# BUG LAMA: step_4 dan step_5 memakai `jq empty` untuk memvalidasi
# /etc/xray/config.json. Config ini SENGAJA memuat baris komentar '#'
# (marker "### user tanggal" dan "##LOCK##" yang ditulis add-ws.sh,
# auto-locked.sh, dst), jadi BUKAN JSON valid. Diuji: jq keluar dengan
# "parse error: Invalid numeric literal" (exit 5) untuk config yang SEHAT,
# sementara `xray run -test` menerimanya (exit 0). Akibatnya tool ini
# SELALU melaporkan "Konfigurasi tidak valid" dan menawarkan nano.
# Sekarang validasi memakai xray -test, dengan jq hanya sebagai cadangan
# bila xray tidak terpasang.
validate_xray_config() {
    local cfg="$1"
    # BUG LAMA: kalau script dijalankan bukan sebagai root, xray -test gagal
    # dengan "permission denied" dan tool melaporkan "config tidak valid"
    # padahal config-nya sehat. Itu menyesatkan. Bedakan kasusnya.
    if [ ! -e "$cfg" ]; then
        echo "❌ File tidak ada: $cfg"
        return 1
    fi
    if [ ! -r "$cfg" ]; then
        echo "⚠️  Tidak bisa membaca $cfg (permission denied) — jalankan sebagai root."
        return 2
    fi
    if command -v xray >/dev/null 2>&1; then
        local out rc
        out="$(xray run -test -config "$cfg" 2>&1)"
        rc=$?
        if printf '%s' "$out" | grep -qi 'permission denied'; then
            echo "⚠️  xray -test tidak bisa membaca $cfg (permission denied) — jalankan sebagai root."
            return 2
        fi
        # Exit code adalah penentu utama. Config rusak keluar non-zero (mis. 23)
        # walau pesan errornya tidak cocok pola teks apa pun.
        if [ "$rc" -ne 0 ]; then
            printf '%s\n' "$out" | grep -i 'failed\|invalid\|error' | head -3
            return 1
        fi
        return 0
    fi
    if command -v jq >/dev/null 2>&1; then
        jq empty "$cfg" 2>/dev/null && return 0
        echo "(jq menolak; config berkomentar memang bukan JSON valid)"
        return 1
    fi
    echo "(xray dan jq tidak tersedia — validasi dilewati)"
    return 0
}

fix_and_retry() {
    local step=$1
    local fix_func=$2

    echo -ne "\n🛠 Apakah Anda ingin mencoba memperbaiki masalah ini? (y/n): "
    read -r confirm
    if [[ $confirm == "y" ]]; then
        "$fix_func"
        echo -e "\n🔁 Menjalankan ulang langkah #$step untuk memastikan perbaikan..."
        "step_$step"
    fi
}

step_1() {
    echo "[1] Mengecek status layanan Xray..."
    if systemctl is-active --quiet xray; then
        echo "✅ Xray sedang berjalan."
    else
        echo "❌ Xray TIDAK berjalan."
        systemctl status xray --no-pager
        fix_and_retry 1 "fix_step_1"
    fi
}
fix_step_1() {
    echo "🔧 Mencoba menjalankan ulang layanan Xray..."

    # Pastikan direktori log ada
    if [ ! -d /var/log/xray ]; then
        echo "Membuat direktori /var/log/xray..."
        mkdir -p /var/log/xray
    fi

    # Pastikan file access.log ada
    if [ ! -f /var/log/xray/access.log ]; then
        echo "Membuat file /var/log/xray/access.log..."
        touch /var/log/xray/access.log
    fi

    # Dapatkan user yang digunakan oleh service xray dari systemd
    XRAY_USER=$(grep '^User=' /etc/systemd/system/xray.service | cut -d= -f2)
    if [ -z "$XRAY_USER" ]; then
        XRAY_USER="nobody"
        echo "User Xray tidak ditemukan, default ke 'nobody'"
    else
        echo "User Xray ditemukan: $XRAY_USER"
    fi

    # Ubah kepemilikan ke user dan grup service xray
    echo "Mengubah kepemilikan /var/log/xray ke $XRAY_USER:$XRAY_USER ..."
    chown -R "$XRAY_USER":"$XRAY_USER" /var/log/xray

    # Set permission yang tepat
    chmod 755 /var/log/xray
    chmod 644 /var/log/xray/access.log

    # Restart layanan xray
    systemctl restart xray
}

step_2() {
    echo -e "\n[2] Mengecek port Trojan (443 & 80)..."
    # BUG LAMA: pola ':443|:80' juga cocok dengan ':8080', ':8000', ':80xx'
    # sehingga port 443/80 yang TERTUTUP bisa dilaporkan terbuka. Sekarang
    # dicocokkan per-port dengan batas akhir yang tegas.
    local missing=""
    for p in 443 80; do
        # ss -H = tanpa header. Kolom 5 = Local Address:Port (kolom 4 adalah
        # Send-Q). Tanpa -H, baris header ikut terbaca dan kolomnya bergeser.
        if ss -H -tuln 2>/dev/null | awk '{print $5}' | grep -qE "[:.]${p}\$"; then
            echo "✅ Port ${p} terbuka."
        else
            echo "❌ Port ${p} TIDAK terbuka!"
            missing="$missing $p"
        fi
    done
    [ -n "$missing" ] && echo "   port bermasalah:$missing"
}

step_3() {
    echo -e "\n[3] Cek apakah Xray aktif di port dengan PID..."
    ss -tnlp | grep xray || echo "❌ Xray tidak terlihat mendengarkan pada port manapun."
}

step_4() {
    echo -e "\n[4] Validasi konfigurasi utama Xray (/etc/xray/config.json)..."
    CONFIG1="/etc/xray/config.json"
    if [ -f "$CONFIG1" ]; then
        validate_xray_config "$CONFIG1"
        case $? in
            0) echo "✅ Konfigurasi $CONFIG1 valid." ;;
            2) echo "ℹ️  $CONFIG1 tidak dapat diperiksa (bukan berarti rusak)." ;;
            *) echo "❌ Konfigurasi $CONFIG1 tidak valid!"
               fix_and_retry 4 "fix_step_4" ;;
        esac
    else
        echo "❌ File $CONFIG1 tidak ditemukan!"
    fi
}
fix_step_4() {
    echo "Silakan perbaiki file JSON secara manual (karena otomatisasi berisiko)."
    # BUG LAMA: `nano` dipanggil langsung; kalau tidak terpasang, muncul
    # "command not found" dan tidak ada editor yang terbuka.
    if command -v nano >/dev/null 2>&1; then
        nano /etc/xray/config.json
    elif command -v vi >/dev/null 2>&1; then
        vi /etc/xray/config.json
    else
        echo "Editor tidak tersedia. Sunting manual: /etc/xray/config.json"
    fi
}

step_5() {
    echo -e "\n[5] Validasi konfigurasi systemd Xray (/usr/local/etc/xray/config.json)..."
    CONFIG2="/usr/local/etc/xray/config.json"
    if [ -f "$CONFIG2" ]; then
        validate_xray_config "$CONFIG2"
        case $? in
            0) echo "✅ Konfigurasi $CONFIG2 valid." ;;
            2) echo "ℹ️  $CONFIG2 tidak dapat diperiksa (bukan berarti rusak)." ;;
            *) echo "❌ Konfigurasi $CONFIG2 tidak valid!"
               fix_and_retry 5 "fix_step_5" ;;
        esac
    else
        echo "❌ File $CONFIG2 tidak ditemukan!"
    fi
}
fix_step_5() {
    echo "Silakan perbaiki file JSON secara manual (karena otomatisasi berisiko)."
    if command -v nano >/dev/null 2>&1; then
        nano /usr/local/etc/xray/config.json
    elif command -v vi >/dev/null 2>&1; then
        vi /usr/local/etc/xray/config.json
    else
        echo "Editor tidak tersedia. Sunting manual: /usr/local/etc/xray/config.json"
    fi
}

step_6() {
    echo -e "\n[6] Mengecek sertifikat TLS..."
    CERT="/etc/xray/xray.crt"
    KEY="/etc/xray/xray.key"
    if [ -f "$CERT" ] && [ -f "$KEY" ]; then
        echo "✅ Sertifikat ditemukan: $CERT dan $KEY"
        # BUG LAMA: $CERT tanpa kutip, dan `openssl` tidak dicek ada/tidak.
        # Selain itu `-text | grep 'Not After'` memotong info penting;
        # -enddate lebih tepat dan tidak bergantung format teks.
        if command -v openssl >/dev/null 2>&1; then
            openssl x509 -in "$CERT" -noout -enddate 2>/dev/null \
                || echo "⚠️  Gagal membaca sertifikat (mungkin bukan PEM yang valid)."
        else
            echo "⚠️  'openssl' tidak terpasang — tidak bisa membaca masa berlaku."
        fi
    else
        echo "❌ Sertifikat TLS tidak ditemukan!"
        fix_and_retry 6 "fix_step_6"
    fi
}
fix_step_6() {
    echo "🔐 Sertifikat hilang. Apakah Anda ingin mencoba membuat ulang dengan acme.sh atau certbot."
    echo "Silakan instal ulang SSL Anda."
}

step_7() {
    echo -e "\n[7] Validasi permission xray.key dan direktori..."
    ls -l /etc/xray/xray.key 2>/dev/null
    ls -ld /etc/xray 2>/dev/null
}

step_8() {
    echo -e "\n[8] Cek apakah domain mengarah ke IP VPS..."
    CONFIG2="/usr/local/etc/xray/config.json"

    # BUG LAMA: domain diambil lewat `jq` dari config yang berisi baris
    # komentar '#', jadi jq SELALU gagal dan $DOMAIN kosong. Lalu
    # `dig +short ""` juga kosong, sehingga perbandingan selalu "tidak
    # mengarah ke IP VPS" walau DNS-nya benar.
    # Sekarang: ambil dari file domain yang dipakai installer, dengan jq
    # sebagai cadangan (dan jq hanya jalan bila config benar-benar JSON).
    DOMAIN=""
    for src in /etc/xray/domain /etc/v2ray/domain /root/domain; do
        if [ -s "$src" ]; then
            DOMAIN="$(tr -d '[:space:]' < "$src")"
            [ -n "$DOMAIN" ] && break
        fi
    done
    if [ -z "$DOMAIN" ] && [ -f "$CONFIG2" ] && command -v jq >/dev/null 2>&1; then
        DOMAIN="$(jq -r '..|objects|select(has("serverName"))|.serverName' "$CONFIG2" 2>/dev/null | head -n1)"
    fi

    # BUG LAMA: `curl -s ifconfig.me` tanpa timeout bisa menggantung lama.
    MYIP="$(curl -s --max-time 8 https://ifconfig.me 2>/dev/null)"
    [ -z "$MYIP" ] && MYIP="$(curl -s --max-time 8 https://api.ipify.org 2>/dev/null)"
    [ -z "$MYIP" ] && MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"

    if [ -z "$DOMAIN" ]; then
        echo "❌ Domain tidak bisa ditentukan (file domain kosong/tidak ada)."
        return
    fi
    if ! command -v dig >/dev/null 2>&1 && ! command -v getent >/dev/null 2>&1; then
        echo "❌ 'dig'/'getent' tidak tersedia — tidak bisa resolusi DNS."
        return
    fi

    if command -v dig >/dev/null 2>&1; then
        DOMAINIP="$(dig +short "$DOMAIN" A 2>/dev/null | grep -E '^[0-9]+\.' | tail -n1)"
    else
        DOMAINIP="$(getent ahostsv4 "$DOMAIN" 2>/dev/null | awk 'NR==1{print $1}')"
    fi

    echo "Domain yang digunakan: $DOMAIN"
    echo "IP VPS: ${MYIP:-<tidak diketahui>}"
    echo "IP domain: ${DOMAINIP:-<tidak ada record A>}"
    if [ -n "$MYIP" ] && [ -n "$DOMAINIP" ] && [ "$MYIP" = "$DOMAINIP" ]; then
        echo "✅ Domain mengarah ke IP VPS"
    else
        echo "❌ Domain TIDAK mengarah ke IP VPS"
        fix_and_retry 8 "fix_step_8"
    fi
}
fix_step_8() {
    echo "🔁 Periksa DNS dan pastikan domain diarahkan ke IP VPS Anda."
    echo "Silakan update record A dari domain Anda."
}

step_9() {
    echo -e "\n[9] Cek akun Trojan yang aktif..."
    # BUG LAMA: script ini mencari /etc/xray/trojan-clients.json, file yang
    # TIDAK PERNAH dibuat oleh script mana pun di repo ini (dikonfirmasi
    # dengan grep). Hasilnya selalu "File akun tidak ditemukan".
    # Akun trojan yang sebenarnya ada sebagai blok marker "#! user tanggal"
    # di dalam /etc/xray/config.json. Itu yang dibaca sekarang.
    local cfg="/etc/xray/config.json"
    if [ ! -f "$cfg" ]; then
        echo "❌ Config tidak ditemukan: $cfg"
        return
    fi
    local n
    n="$(grep -cE '^#![[:space:]]+' "$cfg" 2>/dev/null)"
    n="${n:-0}"
    if [ "$n" -eq 0 ]; then
        echo "Tidak ada akun Trojan di $cfg"
        return
    fi
    echo "Daftar akun Trojan ($n):"
    grep -E '^#![[:space:]]+' "$cfg" | sed 's/^#![[:space:]]*//' | awk '{printf "  %-24s exp: %s\n", $1, $2}'
}

step_10() {
    echo -e "\n[10] Cek log error Xray..."
    ERROR_LOG="/var/log/xray/error.log"
    if [ -f "$ERROR_LOG" ] && [ ! -r "$ERROR_LOG" ]; then
        echo "⚠️  $ERROR_LOG tidak bisa dibaca (permission denied) — jalankan sebagai root."
    elif [ -f "$ERROR_LOG" ]; then
        tail -n 20 "$ERROR_LOG"
    else
        echo "❌ Log error tidak ditemukan di $ERROR_LOG"
    fi
}

step_11() {
    echo -e "\n[11] Cek konfigurasi systemd service Xray..."
    SYSTEMD_SERVICE="/etc/systemd/system/xray.service"
    if [ -f "$SYSTEMD_SERVICE" ]; then
        grep -E '^User=|ExecStart=' "$SYSTEMD_SERVICE"
    else
        echo "❌ File unit systemd tidak ditemukan!"
    fi
}

step_12() {
    echo -e "\n[12] Log systemd terbaru untuk Xray..."
    journalctl -u xray -b --no-pager | tail -n 30
}

# =======================
# Main execution
# =======================
# BUG LAMA: tidak ada pemeriksaan root. Tanpa root, banyak langkah gagal
# dengan "permission denied" dan dilaporkan sebagai kerusakan config.
if [ "${EUID}" -ne 0 ]; then
    echo -e "\n⚠️  Script ini sebaiknya dijalankan sebagai root."
    echo -e "    Tanpa root: config tidak terbaca, PID tidak terlihat, log tidak bisa dibuka.\n"
fi

echo -e "\n========== TROJAN XRAY DEBUG TOOL ==========\n"

for i in {1..12}; do
    "step_$i"
done

echo -e "\n✅ Debugging selesai. Silakan periksa hasil di atas.\n"

