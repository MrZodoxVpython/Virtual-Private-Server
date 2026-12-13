#!/bin/bash
#=================================================
#   AUTO REMOVE AKUN KEDALUWARSA (menu 9 / xpnotnormal)
#
#   CATATAN PERBAIKAN
#   - Dulu tiap blok protokol membuat `mktemp -d` + `trap` sendiri (4x), dan
#     trap terakhir menimpa yang sebelumnya -> direktori sementara bocor.
#   - Dulu lock config hanya dipasang di blok Vmess. Vless/Trojan/SS menghapus
#     entri TANPA lock, sehingga bisa bentrok dengan cron auto-lock atau admin
#     yang menambah akun (config korup / akun hilang).
#   - Dulu `date -d "$exp"` tidak dijaga. Tanggal kosong/rusak membuat d1
#     kosong, `$(( ... ))` error, dan perbandingan `-le` gagal.
#   - Dulu `systemctl restart xray` dipanggil di tengah (setelah blok SS),
#     sehingga perubahan Vless/Trojan/SS sesudahnya tidak pernah dimuat.
#   - Dulu `exp` bisa berisi beberapa baris (user punya >1 entri) sehingga
#     pola sed rusak dan tidak ada yang terhapus.
#=================================================

# MYIP tidak dipakai di script ini; dulu tetap memanggil jaringan
# (wget -qO- ...) yang menambah latensi/timeout. Ambil dari cache lokal saja.
MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
echo "Checking VPS"
clear

CONFIG="/etc/xray/config.json"
if [ ! -r "$CONFIG" ]; then
    echo "❌ $CONFIG tidak bisa dibaca — auto remove dibatalkan."
    exit 1
fi

# Satu direktori sementara untuk seluruh proses.
xp_tmpdir="$(mktemp -d)" || exit 1
trap 'rm -rf "$xp_tmpdir"' EXIT

now="$(date +%Y-%m-%d)"
d2="$(date -d "$now" +%s 2>/dev/null)" || d2=""
if [ -z "$d2" ]; then
    echo "❌ Tanggal sistem tidak valid — auto remove dibatalkan."
    exit 1
fi

# Lock config dipasang SEKALI di awal dan dipakai semua blok protokol.
# Fallback no-op bila helper belum terpasang (instalasi lama), supaya
# `xray_lock` tidak menjadi command-not-found.
if [ -r /usr/local/lib/vps-update/xray-lock.sh ]; then
    . /usr/local/lib/vps-update/xray-lock.sh
fi
command -v xray_lock   >/dev/null 2>&1 || xray_lock()   { return 0; }
command -v xray_unlock >/dev/null 2>&1 || xray_unlock() { return 0; }

REMOVED=0

# Escape karakter regex agar marker seperti '#$' tidak dibaca sebagai anchor
# dan '#' tidak dianggap komentar oleh sed.
_re_escape() {
    printf '%s' "$1" | sed -e 's/[][\\.^$*+?(){}|]/\\&/g'
}

# remove_expired <marker>
#   marker literal di awal baris akun:
#     '###' vmess | '#&' vless | '#!' trojan | '#$' shadowsocks
remove_expired() {
    local marker="$1"
    local mre ure ere user exp d1 exp2
    local -a users exps

    mre="$(_re_escape "$marker")"

    mapfile -t users < <(grep -F -- "$marker " "$CONFIG" | cut -d ' ' -f 2 | sort -u)
    [ "${#users[@]}" -eq 0 ] && return 0

    for user in "${users[@]}"; do
        [ -n "$user" ] || continue

        # Seorang user bisa punya beberapa entri (tanggal berbeda).
        mapfile -t exps < <(grep -F -- "$marker $user " "$CONFIG" | cut -d ' ' -f 3 | sort -u)
        for exp in "${exps[@]}"; do
            [ -n "$exp" ] || continue

            # Tanggal kosong/rusak: JANGAN dianggap kedaluwarsa.
            d1="$(date -d "$exp" +%s 2>/dev/null)" || continue
            [ -n "$d1" ] || continue

            exp2=$(( (d1 - d2) / 86400 ))
            [ "$exp2" -le 0 ] || continue

            ure="$(_re_escape "$user")"
            ere="$(_re_escape "$exp")"

            xray_lock 30 || return 1
            sed -i "/^${mre} ${ure} ${ere}/,/^},{/d" "$CONFIG"
            rm -f "/etc/xray/${user}-tls.json" "/etc/xray/${user}-none.json"
            xray_unlock

            REMOVED=$((REMOVED + 1))
        done
    done
    return 0
}

##----- Auto Remove Vmess
remove_expired '###'

##----- Auto Remove Vless
remove_expired '#&'

##----- Auto Remove Trojan
remove_expired '#!'

##----- Auto Remove Shadowsocks
# Akun SS ditulis dengan marker '#$' (lihat xray/shadowshocks/add-ssws.sh),
# bukan '###'. Tanpa blok ini akun SS kedaluwarsa tidak pernah terhapus.
remove_expired '#$'

##------ Auto Remove SSH
hariini="$(date +%d-%m-%Y)"
cut -d: -f1,8 /etc/shadow | sed '/:$/d' > "$xp_tmpdir/expirelist.txt"
totalaccounts="$(wc -l < "$xp_tmpdir/expirelist.txt")"
for ((i = 1; i <= totalaccounts; i++)); do
    tuserval="$(head -n "$i" "$xp_tmpdir/expirelist.txt" | tail -n 1)"
    username="$(echo "$tuserval" | cut -f1 -d:)"
    # Simpan nama asli tanpa padding untuk userdel (padding hanya untuk tampilan)
    username_raw="$username"
    userexp="$(echo "$tuserval" | cut -f2 -d:)"
    # Lewati baris tanpa tanggal expire: `$userexp * 86400` dengan kosong -> error.
    [ -z "$userexp" ] && continue
    userexpireinseconds=$((userexp * 86400))
    tglexp="$(date -d "@$userexpireinseconds")"
    tgl="$(echo "$tglexp" | awk -F" " '{print $3}')"
    while [ ${#tgl} -lt 2 ]; do
        tgl="0$tgl"
    done
    while [ ${#username} -lt 15 ]; do
        username="$username "
    done
    bulantahun="$(echo "$tglexp" | awk -F" " '{print $2,$6}')"
    todaystime="$(date +%s)"
    if [ "$userexpireinseconds" -lt "$todaystime" ]; then
        userdel --force "$username_raw"
    fi
done

# Restart SEKALI di akhir, hanya bila ada perubahan.
if [ "$REMOVED" -gt 0 ]; then
    systemctl restart xray >/dev/null 2>&1
fi
