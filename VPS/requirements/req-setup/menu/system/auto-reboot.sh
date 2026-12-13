#!/bin/bash
#tokomard

BRed='\e[1;31m'
BGreen='\e[1;32m'
BYellow='\e[1;33m'
BBlue='\e[1;34m'
BPurple='\e[1;35m'
NC='\e[0m'
# MYIP tidak dipakai di script ini; dulu tetap memanggil jaringan
# (wget -qO- ...) yang menambah latensi/timeout. Ambil dari cache lokal saja.
MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
echo "Checking VPS"
clear
# Selalu tulis ulang (idempoten). Dulu hanya dibuat bila file BELUM ada,
# sehingga VPS yang sudah punya versi lama/rusak tidak pernah diperbaiki.
cat > /usr/local/bin/reboot_otomatis <<'REBOOT_EOF'
#!/bin/bash
tanggal=$(date +"%m-%d-%Y")
waktu=$(date +"%T")
echo "Server successfully rebooted on the date of $tanggal hit $waktu." >> /root/log-reboot.txt
# Jaga log tetap kecil: simpan 500 baris terakhir saja.
if [ "$(wc -l < /root/log-reboot.txt 2>/dev/null || echo 0)" -gt 1000 ]; then
    tail -n 500 /root/log-reboot.txt > /root/log-reboot.txt.tmp \
        && mv /root/log-reboot.txt.tmp /root/log-reboot.txt
fi
/sbin/shutdown -r now
REBOOT_EOF
chmod 755 /usr/local/bin/reboot_otomatis
clear
echo -e "\e[1;33m -------------------------------------------------\e[0m"
echo -e "\e[1;34m                 AUTO-REBOOT MENU                 \e[0m"
echo -e "\e[1;33m -------------------------------------------------\e[0m"
echo -e ""
echo -e "\e[1;35m 1 \e[0m Set Auto-Reboot Setiap 1 Jam"
echo -e "\e[1;35m 2 \e[0m Set Auto-Reboot Setiap 6 Jam"
echo -e "\e[1;35m 3 \e[0m Set Auto-Reboot Setiap 12 Jam"
echo -e "\e[1;35m 4 \e[0m Set Auto-Reboot Setiap 1 Hari"
echo -e "\e[1;35m 5 \e[0m Set Auto-Reboot Setiap 1 Minggu"
echo -e "\e[1;35m 6 \e[0m Set Auto-Reboot Setiap 1 Bulan"
echo -e "\e[1;35m 7 \e[0m Matikan Auto-Reboot"
echo -e "\e[1;35m 8 \e[0m View reboot log"
echo -e "\e[1;35m 9 \e[0m Remove reboot log"
echo -e ""
echo -e "\e[1;35m 0 \e[0m Back To Menu"
echo -e ""
echo -e "\e[1;34m Press x or [ Ctrl+C ] To-Exit \e[0m"
echo -e ""
echo -e "\e[1;33m -------------------------------------------------\e[0m"
echo -e ""
read -p " Select menu : " x
# Validasi: 'test "$x" -eq N' tetap error bila x kosong/non-angka.
if ! [[ "$x" =~ ^[0-9]+$ ]]; then
  echo -e "\e[1;31mInput tidak valid. Masukkan angka menu.\e[0m"
  sleep 1
  m-system
  exit 0
fi
if test "$x" -eq 1; then
echo "10 * * * * root /usr/local/bin/reboot_otomatis" > /etc/cron.d/reboot_otomatis
# cron mengabaikan file di /etc/cron.d yang bukan 0644.
chmod 644 /etc/cron.d/reboot_otomatis 2>/dev/null
echo "Auto-Reboot has been set every an hour."
elif test "$x" -eq 2; then
echo "10 */6 * * * root /usr/local/bin/reboot_otomatis" > /etc/cron.d/reboot_otomatis
# cron mengabaikan file di /etc/cron.d yang bukan 0644.
chmod 644 /etc/cron.d/reboot_otomatis 2>/dev/null
echo "Auto-Reboot has been successfully set every 6 hours."
elif test "$x" -eq 3; then
echo "10 */12 * * * root /usr/local/bin/reboot_otomatis" > /etc/cron.d/reboot_otomatis
# cron mengabaikan file di /etc/cron.d yang bukan 0644.
chmod 644 /etc/cron.d/reboot_otomatis 2>/dev/null
echo "Auto-Reboot has been successfully set every 12 hours."
elif test "$x" -eq 4; then
echo "10 0 * * * root /usr/local/bin/reboot_otomatis" > /etc/cron.d/reboot_otomatis
# cron mengabaikan file di /etc/cron.d yang bukan 0644.
chmod 644 /etc/cron.d/reboot_otomatis 2>/dev/null
echo "Auto-Reboot has been successfully set once a day."
elif test "$x" -eq 5; then
# Dulu `10 0 */7 * *`: kolom ke-3 adalah TANGGAL, jadi artinya tanggal
# 1, 8, 15, 22, 29 — bukan "setiap 7 hari", dan di bulan pendek bisa
# tidak pernah jalan. `* * 0` = setiap hari Minggu.
echo "10 0 * * 0 root /usr/local/bin/reboot_otomatis" > /etc/cron.d/reboot_otomatis
# cron mengabaikan file di /etc/cron.d yang bukan 0644.
chmod 644 /etc/cron.d/reboot_otomatis 2>/dev/null
echo "Auto-Reboot has been successfully set once a week (Sunday 00:10)."
elif test "$x" -eq 6; then
echo "10 0 1 * * root /usr/local/bin/reboot_otomatis" > /etc/cron.d/reboot_otomatis
# cron mengabaikan file di /etc/cron.d yang bukan 0644.
chmod 644 /etc/cron.d/reboot_otomatis 2>/dev/null
echo "Auto-Reboot has been successfully set once a month."
elif test "$x" -eq 7; then
rm -f /etc/cron.d/reboot_otomatis
echo "Auto-Reboot successfully TURNED OFF."
elif test "$x" -eq 8; then
if [ ! -e /root/log-reboot.txt ]; then
	clear
    echo -e "\e[1;33m -------------------------------------------------\e[0m"
    echo -e "\e[1;34m                  AUTO-REBOOT LOG                 \e[0m"
    echo -e "\e[1;33m -------------------------------------------------\e[0m"
    echo -e ""
    echo " No reboot activity found \e[0m"
    echo -e ""
    echo -e "\e[1;33m -------------------------------------------------\e[0m"
    echo ""
    read -n 1 -s -r -p "Press any key to back on menu"
    auto-reboot
	else
	clear
    echo -e "\e[1;33m -------------------------------------------------\e[0m"
    echo -e "\e[1;34m                   AUTO-REBOOT LOG         	   \e[0m"
    echo -e "\e[1;33m -------------------------------------------------\e[0m"
    echo -e ""    
	echo ' LOG REBOOT \e[0m'
	cat /root/log-reboot.txt
    echo -e ""
    echo -e "\e[1;33m -------------------------------------------------\e[0m"
    echo ""
    read -n 1 -s -r -p "Press any key to back on menu"
    auto-reboot    
fi
elif test "$x" -eq 9; then
clear
echo -e "\e[1;33m -------------------------------------------------\e[0m"
echo -e "\e[1;34m                  AUTO-REBOOT LOG                 \e[0m"
echo -e "\e[1;33m -------------------------------------------------\e[0m"
echo -e ""  
echo "" > /root/log-reboot.txt
echo " Auto Reboot Log successfully deleted! \e[0m"
echo -e ""
echo -e "\e[1;33m -------------------------------------------------\e[0m"
echo ""
read -n 1 -s -r -p "Press any key to back on menu"
auto-reboot 
elif test "$x" -eq 0; then
clear
m-system
else
clear
echo ""
echo "Options Not Found In Menu"
echo ""
read -n 1 -s -r -p "Press any key to back on menu"
auto-reboot 
fi
