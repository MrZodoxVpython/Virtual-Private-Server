#!/bin/bash
#TOKOMARD
#MRZODOXVPYTHON
#BENJAMIN.WICKMAN

# Warna dan Simbol
RED='\033[0;31m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
BLUE='\033[1;34m'
BOLD='\033[1m'
NC='\033[0m'

# BUG LAMA: tanpa timeout. Kalau ifconfig.me lambat, menu utama menggantung
# sebelum sempat tampil. Fallback ke sumber lain + cache lokal.
IPVPS=$(curl -s --max-time 8 https://ifconfig.me 2>/dev/null)
[ -z "$IPVPS" ] && IPVPS=$(curl -s --max-time 8 https://api.ipify.org 2>/dev/null)
[ -z "$IPVPS" ] && IPVPS=$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)

function banner() {
    clear
    echo -e "${BLUE}${BOLD}"
    echo -e "╔════════════════════════════════════════════════════════╗"
    echo -e "║                🌐  VPS Web Admin Panel  🌐             ║"
    echo -e "╚════════════════════════════════════════════════════════╝${NC}"
}

function menu_webadmin() {
    banner
    echo -e "${CYAN}╔════════════════════════════════════════════════════════╗"
    echo -e "║${YELLOW} [1] 🚀 Install Web Admin Panel (Caddy + PHP)            ${CYAN}║"
    echo -e "║${YELLOW} [2] 🔧 Jalankan PHP Web Server (tanpa Caddy)           ${CYAN}║"
    echo -e "║${YELLOW} [3] 🌍 Lihat URL Panel Web                             ${CYAN}║"
    echo -e "║${YELLOW} [4] 📝 Edit Web Admin Panel                            ${CYAN}║"
    echo -e "║${YELLOW} [5] 📁 Atur Folder Custom Web untuk Caddy              ${CYAN}║"
    echo -e "║${YELLOW} [0] ❌ Kembali ke Menu Utama                           ${CYAN}║"
    echo -e "╚════════════════════════════════════════════════════════╝${NC}"
    echo ""
    read -p "$(echo -e "${BOLD}Pilih opsi: ${NC}")" pilih

    case $pilih in
        1)
            banner
            echo -e "${GREEN}🚀 Menginstal Caddy + PHP + Panel Web...${NC}"
            apt update && apt install -y php php-fpm curl unzip software-properties-common debian-keyring debian-archive-keyring apt-transport-https

            # Install Caddy
            # Dulu: `curl -1sLf ... | gpg --dearmor -o <keyring>` tanpa cek.
            # Kalau unduhan gagal, gpg membuat keyring KOSONG dan apt lalu
            # menolak repo (atau lebih buruk: memakai repo tanpa verifikasi).
            # Juga: /tmp/caddy.gpg.key bernama tetap -> bisa dibajak symlink
            # karena script ini jalan sebagai root. Pakai mktemp -d.
            caddy_tmpdir="$(mktemp -d)" || { echo "Gagal membuat direktori sementara"; return 1; }
            if curl -fsSL --connect-timeout 10 --max-time 60 \
                    -o "$caddy_tmpdir/caddy.gpg.key" \
                    'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' \
               && [ -s "$caddy_tmpdir/caddy.gpg.key" ] \
               && gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg "$caddy_tmpdir/caddy.gpg.key"; then
                if curl -fsSL --connect-timeout 10 --max-time 60 \
                        -o "$caddy_tmpdir/caddy-stable.list" \
                        'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' \
                   && [ -s "$caddy_tmpdir/caddy-stable.list" ]; then
                    install -m 644 "$caddy_tmpdir/caddy-stable.list" /etc/apt/sources.list.d/caddy-stable.list
                    apt update && apt install caddy -y
                else
                    echo -e "${YELLOW}⚠ Repo Caddy gagal diunduh — Caddy dilewati.${NC}"
                fi
            else
                echo -e "${YELLOW}⚠ GPG key Caddy gagal diunduh — Caddy dilewati.${NC}"
            fi
            rm -rf "$caddy_tmpdir"

            PHP_VERSION=$(php -r "echo PHP_MAJOR_VERSION.'.'.PHP_MINOR_VERSION;")
            PHP_FPM_SERVICE="php${PHP_VERSION}-fpm"

            echo -e "${YELLOW}🌐 Masukkan domain website kamu (Contoh: panel.tokomard.store):${NC}"
            read -p "➤ " DOMAIN_PANEL
            # Validasi: domain kosong/spasi membuat blok Caddyfile tanpa host
            # -> `caddy validate` gagal dan SELURUH situs ikut mati.
            DOMAIN_PANEL="$(printf '%s' "$DOMAIN_PANEL" | tr -d '[:space:]')"
            if ! printf '%s' "$DOMAIN_PANEL" | grep -qE '^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?\.[A-Za-z]{2,}$'; then
                echo -e "${RED}❌ Domain tidak valid: '${DOMAIN_PANEL}'${NC}"
                read -n 1 -s -r -p "Tekan tombol apapun untuk kembali..."
                menu_webadmin
            fi

            # Ambil domain untuk Xray dari file
            XRAY_DOMAIN=$(cat /etc/xray/scdomain)

            # Validasi isi domain
            if [[ -z "$XRAY_DOMAIN" ]]; then
                echo -e "${RED}❌ Domain Xray tidak ditemukan di /etc/xray/scdomain${NC}"
                # Jangan `exit 1`: ini di tengah menu, keluar total membuat
                # panel webadmin tertutup hanya karena domain belum diisi.
                read -n 1 -s -r -p "Tekan tombol apapun untuk kembali..."
                menu_webadmin
            fi
            
            mkdir -p /var/www/html
            # Dulu: `curl -s <url-repo> -o /var/www/html` -> menulis ke direktori = gagal.
            # Yang benar: clone/unduh isi repo ke subdirektori.
            #
            # Panel lama JANGAN dihapus sebelum pengganti terverifikasi. Dulu
            # `rm -rf $PANEL_DIR` dijalankan lebih dulu; kalau clone/unduh gagal,
            # document root jadi kosong dan panel mati.
            PANEL_DIR=/var/www/html/Website-Tokomard-Panel
            _panel_new="$(mktemp -d)" || _panel_new=""
            _panel_ok=0
            if [ -n "$_panel_new" ]; then
                if command -v git >/dev/null 2>&1; then
                    git clone --depth 1 https://github.com/MrZodoxVpython/Website-Tokomard-Panel "$_panel_new/panel" >/dev/null 2>&1 || true
                fi
                if [ ! -f "$_panel_new/panel/index.php" ]; then
                    mkdir -p "$_panel_new/panel"
                    curl -fsSL --connect-timeout 10 --max-time 60 \
                        https://raw.githubusercontent.com/MrZodoxVpython/Website-Tokomard-Panel/main/index.php \
                        -o "$_panel_new/panel/index.php" 2>/dev/null || true
                fi
                # Verifikasi: harus file non-kosong berisi tag PHP, bukan HTML 404.
                if [ -s "$_panel_new/panel/index.php" ] \
                   && grep -qi '<?php' "$_panel_new/panel/index.php" \
                   && ! head -c 200 "$_panel_new/panel/index.php" | grep -qiE '<!doctype|<html|404: not found'; then
                    if command -v php >/dev/null 2>&1; then
                        php -l "$_panel_new/panel/index.php" >/dev/null 2>&1 \
                            && _panel_ok=1 \
                            || echo -e "${RED}⚠ index.php gagal lint PHP — panel tidak dipasang${NC}"
                    else
                        _panel_ok=1
                    fi
                fi
            fi
            if [ "$_panel_ok" -eq 1 ]; then
                rm -rf "$PANEL_DIR"
                mv "$_panel_new/panel" "$PANEL_DIR"
            else
                echo -e "${RED}❌ Gagal mengunduh/verifikasi panel — panel lama dipertahankan${NC}"
            fi
            [ -n "$_panel_new" ] && rm -rf "$_panel_new"
            chown -R www-data:www-data /var/www/html

            cat > /etc/caddy/Caddyfile <<EOF
# Reverse proxy untuk Xray (WS TLS)
${XRAY_DOMAIN} {
    reverse_proxy /trojan-ws 127.0.0.1:25432 {
        transport http {
            versions h1
            read_buffer 0
        }
    }
    reverse_proxy /vmess 127.0.0.1:23456 {
        transport http {
            versions h1
            read_buffer 0
        }
    }
    reverse_proxy /vless 127.0.0.1:14016 {
        transport http {
            versions h1
            read_buffer 0
        }
    }
    reverse_proxy /ss-ws 127.0.0.1:30300 {
        transport http {
            versions h1
            read_buffer 0
        }
    }
}


# website statis HTML
${DOMAIN_PANEL} {
    root * /var/www/html/Website-Tokomard-Panel
    try_files {path} {path}/ /index.html /index.php
    php_fastcgi unix//run/php/${PHP_VERSION}-fpm.sock
    file_server
}
EOF

            systemctl restart $PHP_FPM_SERVICE
            systemctl enable $PHP_FPM_SERVICE

            systemctl restart caddy
            systemctl enable caddy

            echo -e "${GREEN}✅ Sukses! Akses panel di: https://${DOMAIN_PANEL}${NC}"
            read -n 1 -s -r -p "Tekan tombol apapun untuk kembali..."
            menu_webadmin
            ;;

        2)
            banner
            mkdir -p /var/www/html/panel
            # Dulu: `curl -s ... -o /var/www/html/index.php` tanpa -f -> 404
            # tersimpan sebagai index.php berisi "404: Not Found".
            curl -fsSL https://raw.githubusercontent.com/MrZodoxVpython/Website-Tokomard-Panel/main/index.php \
                -o /var/www/html/index.php || {
                    echo -e "${RED}❌ Gagal mengunduh index.php${NC}"
                    read -n 1 -s -r -p "Tekan tombol apapun untuk kembali..."
                    menu_webadmin
                }
            echo -e "${GREEN}🔧 Menjalankan PHP Web Server di port 8080...${NC}"
            # Dulu: `nohup php -S 0.0.0.0:8080 &` tanpa cek. Kalau port sudah
            # dipakai, proses mati diam-diam tapi pesan "✅ aktif" tetap tampil.
            if command -v ss >/dev/null 2>&1 && ss -ltn 2>/dev/null | grep -q ':8080 '; then
                echo -e "${YELLOW}⚠ Port 8080 sudah dipakai — server lama dibiarkan.${NC}"
            else
                nohup php -S 0.0.0.0:8080 -t /var/www/html/ >/var/log/php-webadmin.log 2>&1 &
                sleep 2
                if pgrep -f 'php -S 0.0.0.0:8080' >/dev/null 2>&1; then
                    echo -e "${GREEN}✅ Web panel aktif di: http://${IPVPS}:8080${NC}"
                else
                    echo -e "${RED}❌ PHP server gagal start. Lihat /var/log/php-webadmin.log${NC}"
                fi
            fi
            read -n 1 -s -r -p "Tekan tombol apapun untuk kembali..."
            menu_webadmin
            ;;

        3)
            banner
            echo -e "${CYAN}🌍 Akses Panel Web via:${NC}"
            echo -e "${YELLOW}- https://${DOMAIN_PANEL} (via Caddy)"
            echo -e "${YELLOW}- http://${IPVPS}:8080       (PHP server tanpa Caddy)"
            read -n 1 -s -r -p "Tekan tombol apapun untuk kembali..."
            menu_webadmin
            ;;

        4)
            banner
            EDITOR_PATH="/var/www/html/index.php"
            if [ -f "$EDITOR_PATH" ]; then
                nano "$EDITOR_PATH"
            else
                echo -e "${RED}❌ File tidak ditemukan: $EDITOR_PATH${NC}"
            fi
            read -n 1 -s -r -p "Tekan tombol apapun untuk kembali..."
            menu_webadmin
            ;;

        5)
            banner
            echo -e "${YELLOW}📁 Folder yang tersedia di /var/www/html:${NC}"
            ls -1 /var/www/html
            echo -e "\n${YELLOW}🔧 Masukkan nama folder yang ingin dijadikan root Caddy (contoh: Website-Tokomard-Panel):${NC}"
            read -p "➤ " FOLDER

            # BUG LAMA: $FOLDER dan $DOMAIN_CUSTOM masuk mentah ke Caddyfile.
            # Input seperti "evil.com { root * /etc file_server }" menutup blok
            # dan menyuntik blok Caddy baru yang menyajikan direktori sistem,
            # lalu `systemctl reload caddy` menerapkannya. Juga ".." pada
            # FOLDER bisa lolos uji -d dan keluar dari /var/www/html.
            if ! [[ "$FOLDER" =~ ^[A-Za-z0-9._-]+$ ]] || [[ "$FOLDER" == *..* ]]; then
                echo -e "${RED}❌ Nama folder tidak valid (hanya huruf/angka/titik/strip, tanpa '..').${NC}"
            elif [ ! -d "/var/www/html/$FOLDER" ]; then
                echo -e "${RED}❌ Folder /var/www/html/${FOLDER} tidak ditemukan.${NC}"
            else
                echo -e "${YELLOW}🌐 Masukkan domain untuk folder ini (contoh: panel.tokomard.store):${NC}"
                read -p "➤ " DOMAIN_CUSTOM

                # Validasi domain: label RFC 1123, tanpa spasi/kurung kurawal.
                if ! [[ "$DOMAIN_CUSTOM" =~ ^([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z]{2,}$ ]]; then
                    echo -e "${RED}❌ Domain tidak valid: '${DOMAIN_CUSTOM}'${NC}"
                    echo -e "${YELLOW}   Contoh benar: panel.tokomard.store${NC}"
                elif grep -qF "${DOMAIN_CUSTOM} {" /etc/caddy/Caddyfile 2>/dev/null; then
                    echo -e "${RED}❌ Domain ${DOMAIN_CUSTOM} sudah ada di Caddyfile.${NC}"
                else
                    # Backup dulu; kalau caddy menolak config, kembalikan.
                    CADDY_BK="/root/backup-caddy/Caddyfile.$(date +%Y%m%d-%H%M%S)"
                    mkdir -p "$(dirname "$CADDY_BK")" 2>/dev/null
                    cp -a /etc/caddy/Caddyfile "$CADDY_BK" 2>/dev/null

                    echo "${DOMAIN_CUSTOM} {
                      root * /var/www/html/${FOLDER}
                      try_files {path} {path}/ /index.html /index.php
                      php_fastcgi unix//run/php/php7.4-fpm.sock
                      file_server
                 }" >> /etc/caddy/Caddyfile

                    # BUG LAMA: `systemctl reload caddy` dijalankan tanpa cek.
                    # Kalau Caddyfile tidak valid, reload gagal tapi pesan
                    # "berhasil" tetap dicetak dan config rusak tertinggal.
                    if command -v caddy >/dev/null 2>&1 \
                       && ! caddy validate --config /etc/caddy/Caddyfile >/dev/null 2>&1; then
                        echo -e "${RED}❌ Caddyfile tidak valid — perubahan dibatalkan.${NC}"
                        [ -f "$CADDY_BK" ] && cp -a "$CADDY_BK" /etc/caddy/Caddyfile
                    elif ! systemctl reload caddy 2>/dev/null; then
                        echo -e "${RED}❌ Gagal reload caddy — perubahan dibatalkan.${NC}"
                        [ -f "$CADDY_BK" ] && cp -a "$CADDY_BK" /etc/caddy/Caddyfile
                        systemctl reload caddy 2>/dev/null
                    else
                        echo -e "${GREEN}✅ Domain ${DOMAIN_CUSTOM} sekarang mengarah ke folder /var/www/html/${FOLDER}${NC}"
                    fi
                fi
            fi
            read -n 1 -s -r -p "Tekan tombol apapun untuk kembali..."
            menu_webadmin
            ;;

        0)
            clear
            echo "Kembali ke menu utama..."
            sleep 1
            exit
            ;;
        *)
            echo -e "${RED}❌ Pilihan tidak valid!${NC}"
            sleep 1
            menu_webadmin
            ;;
    esac
}

menu_webadmin
