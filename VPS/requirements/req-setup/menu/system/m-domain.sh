#!/bin/bash

# MYIP tidak dipakai di script ini; dulu tetap memanggil jaringan
# (wget -qO- ...) yang menambah latensi/timeout. Ambil dari cache lokal saja.
MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
echo "Checking VPS"
clear
echo -e "\e[33m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[0;100;33m        • DOMAIN MENU •            \E[0m"
echo -e "\e[33m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "" 
echo -e " [\e[36m•1\e[0m] CHANGE DOMAIN VPS"
echo -e " [\e[36m•2\e[0m] RENEW CERTIFICATE DOMAIN"
echo -e ""
echo -e " [\e[31m•0\e[0m] \e[31mBACK TO MENU\033[0m"
echo -e   ""
echo -e   "Press x or [ Ctrl+C ] • To-Exit"
echo -e   ""
echo -e "\e[33m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e ""
read -p " Select menu : " opt
echo -e ""
case $opt in
1) clear
   # Cek dulu: bila update.sh belum memasang helper-nya, jangan lempar
   # "command not found" mentah ke layar.
   if command -v add-host >/dev/null 2>&1; then add-host
   else echo "add-host: command not found (jalankan update script)"; sleep 2; m-domain; fi ;;
2) clear
   if command -v certv2ray >/dev/null 2>&1; then certv2ray
   else echo "certv2ray: command not found (jalankan update script)"; sleep 2; m-domain; fi ;;
0) clear ; m-system ;;
x) exit ;;
*) echo "Benjamin-notif: Menu tidak tersedia!" ; sleep 1 ; m-domain ;;
esac
