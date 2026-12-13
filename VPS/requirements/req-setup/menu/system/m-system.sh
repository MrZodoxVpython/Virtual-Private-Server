#!/bin/bash

# MYIP tidak dipakai di script ini; dulu tetap memanggil jaringan
# (wget -qO- ...) yang menambah latensi/timeout. Ambil dari cache lokal saja.
MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
echo "Checking VPS"
clear
echo -e "\e[33m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[0;100;33m          • SYSTEM MENU •          \E[0m"
echo -e "\e[33m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e ""
echo -e " [\e[36m•1\e[0m] Panel Domain"
echo -e " [\e[36m•2\e[0m] Speedtest VPS"
echo -e " [\e[36m•3\e[0m] Set Auto Reboot"
echo -e " [\e[36m•4\e[0m] Restart All Service"
echo -e " [\e[36m•5\e[0m] Cek Bandwith"
echo -e " [\e[36m•6\e[0m] Install TCP BBR"
echo -e " [\e[36m•7\e[0m] Dns Changer"
echo -e " [\e[36m•8\e[0m] Set Udp VPS"    
echo -e " [\e[36m•9\e[0m] Cek Status Service"   
echo -e " [\e[36m•10\e[0m] Install Bot Panel"   
echo -e " [\e[36m•11\e[0m] Clear Disk"   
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
1) clear ; m-domain ; exit ;;
2) clear
   # speedtest-bin adalah ELF x86-64 statis: di VPS ARM (Oracle Ampere,
   # Hetzner CAX, dll) file ini gagal dieksekusi ("cannot execute binary file").
   # Deteksi arsitektur dan pakai speedtest resmi bila tidak cocok.
   if [ "$(uname -m)" = "x86_64" ] && [ -x /usr/bin/speedtest ]; then
       speedtest
   elif command -v speedtest >/dev/null 2>&1; then
       speedtest
   else
       echo "⚠  speedtest-bin hanya untuk x86_64 (arsitektur ini: $(uname -m))."
       echo "   Pasang versi resmi: curl -s https://install.speedtest.net/app/cli/install.deb.sh | bash"
       echo "   lalu: apt install -y speedtest"
       read -n 1 -s -r -p "Press any key to back on menu"
       m-system
   fi ;;
3) clear ; auto-reboot ; exit ;;
4) clear ; restart ; exit ;;
5) clear ; bw ; exit ;;
6) clear ; m-tcp ; exit ;;
7) clear ; m-dns ; exit ;;
8) clear
   # `curl -fsSL ... -o file && chmod +x && ./file`: kalau unduhan mengembalikan
   # halaman error/HTML (200 tapi bukan script), file tetap dieksekusi.
   # Verifikasi dulu bahwa isinya benar-benar shell script.
   if curl -fsSL --connect-timeout 10 --max-time 60 "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/udp.sh" -o /root/udp.sh \
      && head -c 64 /root/udp.sh | grep -q '^#!' \
      && bash -n /root/udp.sh 2>/dev/null; then
       chmod +x /root/udp.sh
       ( cd /root && ./udp.sh )
   else
       echo "❌ Gagal mengunduh udp.sh (atau isinya tidak valid). Tidak dieksekusi."
       rm -f /root/udp.sh
       read -n 1 -s -r -p "Press any key to back on menu"
       m-system
   fi ;;
9) clear ; running ;;
10) clear
    if curl -fsSL --connect-timeout 10 --max-time 60 "https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/requirements/req-setup/xolpanel.sh" -o /root/xolpanel.sh \
       && head -c 64 /root/xolpanel.sh | grep -q '^#!' \
       && bash -n /root/xolpanel.sh 2>/dev/null; then
        chmod +x /root/xolpanel.sh
        ( cd /root && ./xolpanel.sh )
    else
        echo "❌ Gagal mengunduh xolpanel.sh (atau isinya tidak valid). Tidak dieksekusi."
        rm -f /root/xolpanel.sh
        read -n 1 -s -r -p "Press any key to back on menu"
        m-system
    fi ;;
11) clear
    # Dulu blok ini ditulis sebagai heredoc mentah di dalam `case`, lengkap
    # dengan "#!/bin/bash" — sehingga shebang itu ikut tercetak/tereksekusi
    # sebagai perintah. Sekarang perintah biasa.
    # `truncate` pada file yang tidak ada mencetak error dan (karena tidak
    # dicek) membuat menu tampak rusak. Pakai `: > file` yang membuat file
    # bila belum ada, dan jangan sentuh log yang memang tidak dipakai.
    for _log in /var/log/xray/error.log /var/log/xray/access.log \
                /var/log/nginx/access.log /var/log/syslog /var/log/syslog.1; do
        [ -e "$_log" ] && : > "$_log" 2>/dev/null
    done
    rm -f /var/log/nginx/access.log.1 2>/dev/null
    systemctl restart xray 2>/dev/null
    systemctl restart nginx 2>/dev/null
    echo "Clean logs run at $(date)" >> /var/log/clean-logs.log 2>/dev/null
    echo "✅ Log dibersihkan."
    read -n 1 -s -r -p "Press any key to back on menu"
    m-system
    ;;

0) clear ; menu ; exit ;;
x) exit ;;
*) echo -e "" ; echo "Benjamin-notif: Menu tidak tersedia!" ; sleep 1 ; m-system ;;
esac
