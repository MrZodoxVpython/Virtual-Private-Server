#!/bin/bash

# MYIP tidak dipakai di script ini; dulu tetap memanggil jaringan
# (wget -qO- ...) yang menambah latensi/timeout. Ambil dari cache lokal saja.
MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
echo "Checking VPS"
clear
# BUG LAMA: `cekray` diambil dari /root/log-install.txt, padahal penanda
# "XRAY" tidak pernah ditulis ke file itu. Variabelnya juga tidak dipakai
# di script ini, jadi hasilnya hanya `cat` yang gagal dan baris kosong.
# Dihapus supaya tidak menyesatkan.
clear
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo ""
read -rp "Add Subdomain/Tambah Subdomain: " -e host
echo ""
# Validasi WAJIB: $host ditulis mentah ke /var/lib/ipvps.conf, yang dibaca
# oleh hampir semua script lain (usernew, trial, running, bw, ...). Input
# berisi newline/`=` merusak file itu; input berisi spasi membuat domain
# tidak valid dan sertifikat Let's Encrypt gagal terbit.
if ! [[ "$host" =~ ^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,}$ ]]; then
echo "❌ Domain tidak valid (contoh: sub.domain.com)."
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
read -n 1 -s -r -p "Press any key to back on menu"
m-domain
else
echo "IP=$host" > /var/lib/ipvps.conf
echo "$host" > /root/domain
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo "Dont forget to renew cert"
echo ""
read -n 1 -s -r -p "Press any key to back on menu"
m-domain
fi
