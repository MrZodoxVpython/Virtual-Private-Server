#!/bin/bash

# MYIP tidak dipakai di script ini; dulu tetap memanggil jaringan
# (wget -qO- ...) yang menambah latensi/timeout. Ambil dari cache lokal saja.
MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
echo "Checking VPS"
clear
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
echo -e "\E[44;1;39m             ⇱ DELETE USER ⇲               \E[0m"
echo -e "\033[0;34m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"  
echo ""
read -p "Username SSH to Delete : " Pengguna

# Guard: dulu input ini langsung masuk `userdel`. Mengetik "root" (atau user
# sistem lain seperti www-data, daemon) akan MENGHAPUS akun tersebut dari VPS.
# Hanya boleh menghapus akun VPN, yaitu UID >= 1000 dan bukan root.
if ! [[ "$Pengguna" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; then
        echo -e "Failure: nama user tidak valid."
elif getent passwd "$Pengguna" > /dev/null 2>&1; then
        uid="$(id -u "$Pengguna" 2>/dev/null)"
        if [ "$Pengguna" = "root" ] || [ "${uid:-0}" -lt 1000 ]; then
                echo -e "Failure: $Pengguna adalah akun sistem/root — tidak dihapus."
        else
                userdel "$Pengguna" > /dev/null 2>&1
                echo -e "User $Pengguna was removed."
        fi
else
        echo -e "Failure: User $Pengguna Not Exist."
fi

read -n 1 -s -r -p "Press any key to back on menu"
m-sshovpn
