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

#System Dropbear Websocket-SSH Python
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/sshws/service-wsdropbear" /etc/systemd/system/ws-dropbear.service && chmod +x /etc/systemd/system/ws-dropbear.service

#System SSL/TLS Websocket-SSH Python
fetch_file "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/sshws/ws-stunnel.service" /etc/systemd/system/ws-stunnel.service && chmod +x /etc/systemd/system/ws-stunnel.service


#restart service
systemctl daemon-reload

#Enable & Start & Restart ws-dropbear service
if [ -x /usr/local/bin/ws-dropbear ]; then
    systemctl enable ws-dropbear.service
    systemctl start ws-dropbear.service
    systemctl restart ws-dropbear.service
else
    echo "WARN: /usr/local/bin/ws-dropbear tidak ada — service dilewati." >&2
fi

#Enable & Start & Restart ws-openssh service
if [ -x /usr/local/bin/ws-stunnel ]; then
    systemctl enable ws-stunnel.service
    systemctl start ws-stunnel.service
    systemctl restart ws-stunnel.service
else
    echo "WARN: /usr/local/bin/ws-stunnel tidak ada — service dilewati." >&2
fi

rm -rf /root/insshws.sh
