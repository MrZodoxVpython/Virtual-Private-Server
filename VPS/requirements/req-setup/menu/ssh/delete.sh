#!/bin/bash

# MYIP tidak dipakai di script ini; dulu tetap memanggil jaringan
# (wget -qO- ...) yang menambah latensi/timeout. Ambil dari cache lokal saja.
MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
echo "Checking VPS"
clear
               hariini=`date +%d-%m-%Y`
               # File ini dulu hanya di-APPEND setiap kali menu dijalankan,
               # tanpa pernah di-reset -> tumbuh tanpa batas dan isinya
               # duplikat. Reset per run supaya mencerminkan kondisi sekarang.
               : > /usr/local/bin/alluser
               : > /usr/local/bin/deleteduser
               echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
               echo -e "\E[44;1;39m              ⇱ AUTO DELETE ⇲               \E[0m"
               echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"  
               echo "Thank you for removing the EXPIRED USERS"
               echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"  
               # Nama tetap di /tmp bisa dibajak symlink (root yang menulis).
               del_tmpdir="$(mktemp -d)" || exit 1
               trap 'rm -rf "$del_tmpdir"' EXIT
               cat /etc/shadow | cut -d: -f1,8 | sed /:$/d > "$del_tmpdir/expirelist.txt"
               totalaccounts=`cat "$del_tmpdir/expirelist.txt" | wc -l`
               for((i=1; i<=$totalaccounts; i++ ))
               do
               tuserval=`head -n $i "$del_tmpdir/expirelist.txt" | tail -n 1`
               username=`echo $tuserval | cut -f1 -d:`
               userexp=`echo $tuserval | cut -f2 -d:`
               # Lewati baris tanpa tanggal expire (kolom ke-8 kosong).
               # Dulu `$userexp * 86400` dengan kosong -> error aritmetika.
               [ -z "$userexp" ] && continue
               # Simpan nama asli SEBELUM dipadding spasi untuk tampilan.
               # Dulu `userdel $username` memakai nama yang sudah dipadding
               # ("budi           ") sehingga userdel gagal / salah target.
               username_raw="$username"
               userexpireinseconds=$(( $userexp * 86400 ))
               tglexp=`date -d @$userexpireinseconds`             
               tgl=`echo $tglexp |awk -F" " '{print $3}'`
               while [ ${#tgl} -lt 2 ]
               do
               tgl="0"$tgl
               done
               while [ ${#username} -lt 15 ]
               do
               username=$username" " 
               done
               bulantahun=`echo $tglexp |awk -F" " '{print $2,$6}'`
               echo "echo "Expired- User : $username Expire at : $tgl $bulantahun"" >> /usr/local/bin/alluser
               todaystime=`date +%s`
               if [ $userexpireinseconds -ge $todaystime ] ;
               then
		    	:
               else
               echo "echo "Expired- Username : $username are expired at: $tgl $bulantahun and removed : $hariini "" >> /usr/local/bin/deleteduser
	           echo "Username $username that are expired at $tgl $bulantahun removed from the VPS $hariini"
               userdel "$username_raw"
               fi
               done
               echo " "
               echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"  
               
               read -n 1 -s -r -p "Press any key to back on menu"
               m-sshovpn
        
