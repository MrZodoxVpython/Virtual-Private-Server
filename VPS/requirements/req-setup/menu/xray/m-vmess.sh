#!/bin/bash
# MYIP tidak dipakai di script ini; dulu tetap memanggil jaringan
# (wget -qO- ...) yang menambah latensi/timeout. Ambil dari cache lokal saja.
MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
echo "Checking VPS"
clear
echo -e "\e[33m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[0;100;33m       • VMESS MENU •         \E[0m"
echo -e "\e[33m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e ""
echo -e " [\e[36m•1\e[0m] Create Account Vmess "
echo -e " [\e[36m•2\e[0m] Trial Account Vmess "
echo -e " [\e[36m•3\e[0m] Extending Account Vmess "
echo -e " [\e[36m•4\e[0m] Delete Account Vmess "
echo -e " [\e[36m•5\e[0m] Check User Login Vmess "
echo -e " [\e[36m•6\e[0m] User list created Account "
echo -e ""
echo -e " [\e[31m•0\e[0m] \e[31mBACK TO MENU\033[0m"
echo -e ""
echo -e   "Press x or [ Ctrl+C ] • To-Exit"
echo ""
echo -e "\e[33m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e ""
read -p " Select menu :  "  opt
echo -e ""
case $opt in
# Dulu setiap opsi diakhiri `; exit` — subcommand sudah kembali ke menu
# sendiri, jadi `exit` hanya membuat menu tertutup setelah satu aksi.
1) clear ; add-ws ;;
2) clear ; trialvmess ;;
3) clear ; renew-ws ;;
4) clear ; del-ws ;;
5) clear ; cek-ws ;;
6) clear
   # Log baru ada setelah ada akun yang dibuat. Tanpa cek, `cat` mencetak
   # "No such file or directory" lalu menu langsung tertutup.
   if [ -s /etc/log-create-vmess.log ]; then
       cat /etc/log-create-vmess.log
   else
       echo "Belum ada akun vmess yang dibuat (log kosong)."
   fi
   echo ""
   read -n 1 -s -r -p "Press any key to back on menu"
   m-vmess ;;
0) clear ; menu ;;
x) exit ;;
*) echo "Input tidak tersedia! " ; sleep 1 ; m-vmess ;;
esac
