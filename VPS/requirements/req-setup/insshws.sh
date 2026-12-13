#!/bin/bash
clear
cd

# --- fetch_file: unduh dengan verifikasi (fail-closed) ---
# Dulu `wget -O <path-sistem> <url>` tanpa cek: 404/koneksi putus menulis
# file kosong ke path sistem -> service gagal start.
fetch_file() {
    local url="$1" dest="$2" tmp rc=0
    tmp="$(mktemp)" || return 1
    if ! curl -fsSL --connect-timeout 10 --max-time 60 -o "$tmp" "$url"; then
        echo "ERROR: gagal unduh $url" >&2; rm -f "$tmp"; return 1
    fi
    if [ ! -s "$tmp" ]; then
        echo "ERROR: file kosong $url" >&2; rm -f "$tmp"; return 1
    fi
    if head -c 200 "$tmp" | grep -qiE '<!doctype|<html|404: not found'; then
        echo "ERROR: respons HTML/404 dari $url" >&2; rm -f "$tmp"; return 1
    fi
    mkdir -p "$(dirname "$dest")" || { rm -f "$tmp"; return 1; }
    install -m 644 "$tmp" "$dest" || rc=1
    rm -f "$tmp"
    return $rc
}

# Kedua proxy (ws-dropbear & ws-stunnel) sudah ditulis ulang ke Python 3.
# Tanpa python3, service akan gagal start dengan pesan yang membingungkan.
if ! command -v python3 >/dev/null 2>&1; then
    echo "ERROR: python3 tidak ditemukan — proxy websocket tidak bisa jalan." >&2
    echo "       Install dulu: apt install -y python3" >&2
    exit 1
fi

# Install Script Websocket-SSH Python (dengan verifikasi)
WS_OK=1
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/sshws/ws-dropbear" /usr/local/bin/ws-dropbear \
    || { echo "ERROR: ws-dropbear gagal diunduh" >&2; WS_OK=0; }
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/sshws/ws-stunnel" /usr/local/bin/ws-stunnel \
    || { echo "ERROR: ws-stunnel gagal diunduh" >&2; WS_OK=0; }
if [ "$WS_OK" -eq 1 ]; then
    chmod +x /usr/local/bin/ws-dropbear /usr/local/bin/ws-stunnel
else
    echo "ERROR: script websocket tidak lengkap — service tidak diaktifkan." >&2
fi

# Unit file WAJIB ada sebelum service di-enable. Dulu `fetch_file ... && chmod`
# gagal tanpa menghentikan script: `systemctl enable` lalu mencetak error
# mentah, dan `systemctl start` tetap dijalankan pada unit yang tidak ada.
UNIT_OK=1
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/sshws/service-wsdropbear" /etc/systemd/system/ws-dropbear.service \
    || { echo "ERROR: unit ws-dropbear.service gagal dipasang" >&2; UNIT_OK=0; }
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/sshws/ws-stunnel.service" /etc/systemd/system/ws-stunnel.service \
    || { echo "ERROR: unit ws-stunnel.service gagal dipasang" >&2; UNIT_OK=0; }

if [ "$UNIT_OK" -eq 1 ]; then
    chmod 644 /etc/systemd/system/ws-dropbear.service /etc/systemd/system/ws-stunnel.service
else
    echo "ERROR: unit file tidak lengkap — service tidak diaktifkan." >&2
fi

# --- enable_ws_service: enable + restart + VERIFIKASI status ---
# Dulu urutannya enable -> start -> restart tanpa memeriksa hasil, sehingga
# service yang gagal start (mis. python hilang, port terpakai) tetap
# dilaporkan sukses dan user baru tahu setelah tidak bisa connect.
enable_ws_service() {
    local svc="$1" bin="$2"

    if [ ! -x "$bin" ]; then
        echo "WARN: $bin tidak ada — $svc dilewati." >&2
        return 1
    fi
    if [ ! -f "/etc/systemd/system/$svc.service" ]; then
        echo "WARN: unit $svc.service tidak ada — dilewati." >&2
        return 1
    fi

    systemctl enable "$svc.service" >/dev/null 2>&1 \
        || echo "WARN: gagal enable $svc.service" >&2

    # `restart` sudah mencakup start; memanggil start lalu restart hanya
    # membuat service di-restart dua kali.
    if ! systemctl restart "$svc.service" >/dev/null 2>&1; then
        echo "ERROR: $svc.service gagal dijalankan." >&2
        systemctl status "$svc.service" --no-pager -l 2>&1 | tail -n 15 >&2
        return 1
    fi

    # Beri waktu singkat: unit Type=simple bisa langsung mati setelah start.
    sleep 1
    if systemctl is-active --quiet "$svc.service"; then
        echo "OK: $svc.service aktif"
        return 0
    fi
    echo "ERROR: $svc.service tidak aktif setelah restart." >&2
    systemctl status "$svc.service" --no-pager -l 2>&1 | tail -n 15 >&2
    return 1
}

systemctl daemon-reload || echo "WARN: systemctl daemon-reload gagal" >&2

WS_FAIL=0
enable_ws_service ws-dropbear /usr/local/bin/ws-dropbear || WS_FAIL=1
enable_ws_service ws-stunnel /usr/local/bin/ws-stunnel || WS_FAIL=1

if [ "$WS_FAIL" -ne 0 ]; then
    echo "PERINGATAN: sebagian service websocket tidak aktif — periksa output di atas." >&2
fi

# --- write_port_log: tulis daftar port ke /root/log-install.txt ---
# BUG LAMA: menu/ssh/usernew.sh dan menu/ssh/trial.sh mengambil port dari
# /root/log-install.txt, tetapi satu-satunya penulis blok itu adalah
# openvpn.sh — yang TIDAK dipanggil install-setup.sh. Akibatnya baris
# "SSH WS :" dan "SSH SSL WS :" di output akun selalu kosong, dan user
# tidak tahu harus connect ke port berapa.
# Ditulis di sini karena insshws.sh adalah installer terakhir yang tahu
# port websocket yang benar-benar dibuka (2095 langsung, 2096 via stunnel).
write_port_log() {
    local f=/root/log-install.txt tmp
    tmp="$(mktemp)" || return 1

    # Idempoten: buang blok port lama saat reinstall, sisakan baris lain
    # (mis. penanda versi) supaya tidak menumpuk. Header `>>> Service & Port`
    # WAJIB ikut dibuang — kalau tidak, tiap reinstall menambah satu header.
    if [ -f "$f" ]; then
        grep -vE '^   (>>> Service & Port|- (OpenSSH|Dropbear|Stunnel4|SSH Websocket|SSH SSL Websocket|Badvpn|Nginx|OpenVPN|Squid Proxy) )' "$f" > "$tmp" 2>/dev/null || : > "$tmp"
    fi

    {
        echo "   >>> Service & Port"
        echo "   - OpenSSH                  : 22"
        echo "   - Dropbear                 : 143, 109, 110, 69"
        echo "   - Stunnel4                 : 222, 777"
        echo "   - SSH Websocket            : 2095"
        echo "   - SSH SSL Websocket        : 2096"
        echo "   - Badvpn                   : 7100-7900"
        echo "   - Nginx                    : 80, 443"
    } >> "$tmp"

    # `cat >` alih-alih `mv`: pertahankan inode & permission file lama.
    if cat "$tmp" > "$f"; then
        rm -f "$tmp"
        return 0
    fi
    rm -f "$tmp"
    echo "WARN: gagal menulis $f — port di output akun akan memakai nilai default." >&2
    return 1
}
write_port_log || true

# `rm -f` cukup: ini file, bukan direktori. `rm -rf` pada path tetap berbahaya
# bila variabel/path berubah di kemudian hari.
rm -f /root/insshws.sh
