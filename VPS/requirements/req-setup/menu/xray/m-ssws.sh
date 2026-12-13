#!/bin/bash
# MYIP tidak dipakai di script ini; dulu tetap memanggil jaringan
# (wget -qO- ...) yang menambah latensi/timeout. Ambil dari cache lokal saja.
MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
echo "Checking VPS"
clear
echo -e "\e[33m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[0;100;33m      • Shadowsocks Account •          \E[0m"
echo -e "\e[33m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e ""
echo -e " [\e[36m•1\e[0m] Create Account Shadowsocks "
echo -e " [\e[36m•2\e[0m] Create Trial Shadowsocks "
echo -e " [\e[36m•3\e[0m] Extending Account Shadowsocks "
echo -e " [\e[36m•4\e[0m] Delete Account Shadowsocks "
echo -e " [\e[36m•5\e[0m] User list created Account "
echo -e ""
echo -e " [\e[31m•0\e[0m] \e[31mBACK TO MENU\033[0m"
echo -e   ""
echo -e   "Press x or [ Ctrl+C ] • To-Exit"
echo ""
echo -e "\e[33m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e ""
read -p " Select menu : " opt
echo -e ""
case $opt in
1) clear ; add-ssws ;;
2) clear ; trialssws ;;
3) clear ; renew-ssws ;;
4) clear ; del-ssws ;;
5) clear
   # Dulu `cat /etc/log-create-shadowsocks.log ; exit`: bila log belum ada,
   # `cat` error lalu menu langsung tertutup.
   if [ -s /etc/log-create-shadowsocks.log ]; then
       cat /etc/log-create-shadowsocks.log
   else
       echo "Belum ada akun Shadowsocks yang dibuat (log kosong)."
   fi
   echo ""
   read -n 1 -s -r -p "Press any key to back on menu"
   m-ssws ;;
0) clear ; menu ;;
x) exit ;;
*) echo "Input tidak tersedia!" ; sleep 1 ; m-ssws ;;
esac
