#!/bin/bash

# MYIP tidak dipakai di script ini; dulu tetap memanggil jaringan
# (wget -qO- ...) yang menambah latensi/timeout. Ambil dari cache lokal saja.
MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
echo "Checking VPS"
clear
echo " "
echo " "

if [ -e "/var/log/auth.log" ]; then
        LOG="/var/log/auth.log";
fi
if [ -e "/var/log/secure" ]; then
        LOG="/var/log/secure";
fi
# Fail-closed: tanpa LOG, `cat $LOG` membaca stdin dan skrip menggantung.
if [ -z "$LOG" ] || [ ! -r "$LOG" ]; then
        echo "Log autentikasi tidak ditemukan (/var/log/auth.log atau /var/log/secure)."
        exit 1
fi
               
data=( `ps aux | grep -i dropbear | awk '{print $2}'`);
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[0;41;36m         Dropbear User Login       \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo "ID  |  Username  |  IP Address";
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
# Nama tetap di /tmp bisa dibajak symlink (script ini jalan sebagai root).
cek_tmpdir="$(mktemp -d)" || exit 1
trap 'rm -rf "$cek_tmpdir"' EXIT
cat "$LOG" | grep -i dropbear | grep -i "Password auth succeeded" > "$cek_tmpdir/login-db.txt";
for PID in "${data[@]}"
do
        cat "$cek_tmpdir/login-db.txt" | grep "dropbear\[$PID\]" > "$cek_tmpdir/login-db-pid.txt";
        NUM=`cat "$cek_tmpdir/login-db-pid.txt" | wc -l`;
        USER=`cat "$cek_tmpdir/login-db-pid.txt" | awk '{print $10}'`;
        IP=`cat "$cek_tmpdir/login-db-pid.txt" | awk '{print $12}'`;
        if [ "${NUM:-0}" -eq 1 ]; then
                echo "$PID - $USER - $IP";
        fi
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"

done
echo " "
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[0;41;36m          OpenSSH User Login       \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo "ID  |  Username  |  IP Address";
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
cat "$LOG" | grep -i sshd | grep -i "Accepted password for" > "$cek_tmpdir/login-db.txt"
data=( `ps aux | grep "\[priv\]" | sort -k 72 | awk '{print $2}'`);
#benjaminwickman
for PID in "${data[@]}"
do
        cat "$cek_tmpdir/login-db.txt" | grep "sshd\[$PID\]" > "$cek_tmpdir/login-db-pid.txt";
        NUM=`cat "$cek_tmpdir/login-db-pid.txt" | wc -l`;
        USER=`cat "$cek_tmpdir/login-db-pid.txt" | awk '{print $9}'`;
        IP=`cat "$cek_tmpdir/login-db-pid.txt" | awk '{print $11}'`;
        if [ "${NUM:-0}" -eq 1 ]; then
                echo "$PID - $USER - $IP";
        fi
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"

done
if [ -f "/etc/openvpn/server/openvpn-tcp.log" ]; then
        echo " "
        echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
        echo -e "\E[0;41;36m          OpenVPN TCP User Login         \E[0m"
        echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
        echo "Username  |  IP Address  |  Connected Since";
        echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
        cat /etc/openvpn/server/openvpn-tcp.log | grep -w "^CLIENT_LIST" | cut -d ',' -f 2,3,8 | sed -e 's/,/      /g' > "$cek_tmpdir/vpn-login-tcp.txt"
        cat "$cek_tmpdir/vpn-login-tcp.txt"
fi
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"

if [ -f "/etc/openvpn/server/openvpn-udp.log" ]; then
        echo " "
        echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
        echo -e "\E[0;41;36m          OpenVPN UDP User Login         \E[0m"
        echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
        echo "Username  |  IP Address  |  Connected Since";
        echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
        cat /etc/openvpn/server/openvpn-udp.log | grep -w "^CLIENT_LIST" | cut -d ',' -f 2,3,8 | sed -e 's/,/      /g' > "$cek_tmpdir/vpn-login-udp.txt"
        cat "$cek_tmpdir/vpn-login-udp.txt"
fi
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo "";

rm -f "$cek_tmpdir/login-db-pid.txt"
rm -f "$cek_tmpdir/login-db.txt"
rm -f "$cek_tmpdir/vpn-login-tcp.txt"
rm -f "$cek_tmpdir/vpn-login-udp.txt"
read -n 1 -s -r -p "Press any key to back on menu"

m-sshovpn
