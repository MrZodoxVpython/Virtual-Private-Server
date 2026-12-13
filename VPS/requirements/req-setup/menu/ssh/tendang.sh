#!/bin/bash

# MYIP tidak dipakai di script ini; dulu tetap memanggil jaringan
# (wget -qO- ...) yang menambah latensi/timeout. Ambil dari cache lokal saja.
MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
echo "Checking VPS"
clear
MAX=1
if [ -e "/var/log/auth.log" ]; then
        OS=1;
        LOG="/var/log/auth.log";
fi
if [ -e "/var/log/secure" ]; then
        OS=2;
        LOG="/var/log/secure";
fi
# Fail-closed: tanpa LOG, `cat $LOG` membaca stdin dan skrip menggantung.
if [ -z "$LOG" ] || [ ! -r "$LOG" ]; then
        echo "Log autentikasi tidak ditemukan (/var/log/auth.log atau /var/log/secure)."
        exit 1
fi

# Nama tetap di /tmp bisa dibajak symlink (script ini jalan sebagai root).
tendang_tmpdir="$(mktemp -d)" || exit 1
trap 'rm -rf "$tendang_tmpdir"' EXIT

if [ "${OS:-0}" -eq 1 ]; then
	service ssh restart > /dev/null 2>&1;
fi
if [ "${OS:-0}" -eq 2 ]; then
	service sshd restart > /dev/null 2>&1;
fi
	service dropbear restart > /dev/null 2>&1;
				
if [[ ${1+x} ]]; then
        MAX=$1;
fi

        # Rotasi log: tendang dipanggil cron tiap 5 menit dan meng-append
        # /root/log-limit.txt tanpa batas -> lama-lama memenuhi disk.
        # Simpan hanya 500 baris terakhir.
        if [ -f /root/log-limit.txt ] && [ "$(wc -l < /root/log-limit.txt)" -gt 1000 ]; then
                tail -n 500 /root/log-limit.txt > /root/log-limit.txt.tmp \
                        && mv /root/log-limit.txt.tmp /root/log-limit.txt
        fi

        cat /etc/passwd | grep "/home/" | cut -d":" -f1 > /root/user.txt
        username1=( `cat "/root/user.txt" `);
        i="0";
        for user in "${username1[@]}"
			do
                username[$i]=`echo $user | sed 's/'\''//g'`;
                jumlah[$i]=0;
                i=$i+1;
			done
        cat "$LOG" | grep -i dropbear | grep -i "Password auth succeeded" > "$tendang_tmpdir/log-db.txt"
        proc=( `ps aux | grep -i dropbear | awk '{print $2}'`);
        for PID in "${proc[@]}"
			do
                cat "$tendang_tmpdir/log-db.txt" | grep "dropbear\[$PID\]" > "$tendang_tmpdir/log-db-pid.txt"
                NUM=`cat "$tendang_tmpdir/log-db-pid.txt" | wc -l`;
                USER=`cat "$tendang_tmpdir/log-db-pid.txt" | awk '{print $10}' | sed 's/'\''//g'`;
                IP=`cat "$tendang_tmpdir/log-db-pid.txt" | awk '{print $12}'`;
                if [ "${NUM:-0}" -eq 1 ]; then
                        i=0;
                        for user1 in "${username[@]}"
							do
                                if [ "$USER" == "$user1" ]; then
                                        jumlah[$i]=`expr ${jumlah[$i]} + 1`;
                                        pid[$i]="${pid[$i]} $PID"
                                fi
                                i=$i+1;
							done
                fi
			done
        cat "$LOG" | grep -i sshd | grep -i "Accepted password for" > "$tendang_tmpdir/log-db.txt"
        data=( `ps aux | grep "\[priv\]" | sort -k 72 | awk '{print $2}'`);
        for PID in "${data[@]}"
			do
                cat "$tendang_tmpdir/log-db.txt" | grep "sshd\[$PID\]" > "$tendang_tmpdir/log-db-pid.txt";
                NUM=`cat "$tendang_tmpdir/log-db-pid.txt" | wc -l`;
                USER=`cat "$tendang_tmpdir/log-db-pid.txt" | awk '{print $9}'`;
                IP=`cat "$tendang_tmpdir/log-db-pid.txt" | awk '{print $11}'`;
                if [ "${NUM:-0}" -eq 1 ]; then
                        i=0;
                        for user1 in "${username[@]}"
							do
                                if [ "$USER" == "$user1" ]; then
                                        jumlah[$i]=`expr ${jumlah[$i]} + 1`;
                                        pid[$i]="${pid[$i]} $PID"
                                fi
                                i=$i+1;
							done
                fi
        done
        j="0";
        for i in ${!username[*]}
			do
                if [ ${jumlah[$i]} -gt $MAX ]; then
                        date=`date +"%Y-%m-%d %X"`;
                        echo "$date - ${username[$i]} - ${jumlah[$i]}";
                        echo "$date - ${username[$i]} - ${jumlah[$i]}" >> /root/log-limit.txt;
                        # Dulu `kill ${pid[$i]}` tanpa kutip: kalau satu user
                        # punya >1 PID, isinya "123 456" dan tanpa kutip itu
                        # tetap jalan, TAPI SIGTERM saja sering tidak mematikan
                        # dropbear. Pakai -9 dan kutip agar semua PID kena.
                        kill -9 ${pid[$i]} 2>/dev/null;
                        pid[$i]="";
                        j=`expr $j + 1`;
                fi
			done
        if [ "${j:-0}" -gt 0 ]; then
                if [ "${OS:-0}" -eq 1 ]; then
                        service ssh restart > /dev/null 2>&1;
                fi
                if [ "${OS:-0}" -eq 2 ]; then
                        service sshd restart > /dev/null 2>&1;
                fi
                service dropbear restart > /dev/null 2>&1;
                j=0;
		fi
