#!/bin/bash
# MYIP tidak dipakai di script ini; dulu tetap memanggil jaringan
# (wget -qO- ...) yang menambah latensi/timeout. Ambil dari cache lokal saja.
MYIP="$(awk -F= '/^IP=/{print $2; exit}' /var/lib/ipvps.conf 2>/dev/null)"
echo "Checking Your VPS"
clear
# Animasi loading sederhana
loading_animation() {
    local message="$1"
    local delay=0.1
    local frames=("/" "-" "\\" "|")

    echo -ne "[INFO] $message "
    for i in {1..10}; do
        for frame in "${frames[@]}"; do
            echo -ne "\r[INFO] $message $frame"
            sleep $delay
        done
    done
    echo -ne "\r[INFO] $message [DONE]\n"
}

clear
echo -e "\033[32m=== RAM Cache Cleaner ===\033[0m\n"

# Step 1: Sync filesystem
loading_animation "Flushing file system to disk..."
sync

# Step 2: Clear all caches
# Dulu `echo 3 > /proc/sys/vm/drop_caches` tanpa cek: bila bukan root (atau
# /proc mounted read-only di container), penulisan gagal tapi script tetap
# mencetak "Cache cleared successfully!". Sekarang hasilnya diverifikasi.
loading_animation "Dropping all system caches..."
_dropped=0
if [ "$(id -u)" -eq 0 ] && [ -w /proc/sys/vm/drop_caches ]; then
    echo 3 > /proc/sys/vm/drop_caches 2>/dev/null && _dropped=1
fi

# Step 3: Done
if [ "$_dropped" -eq 1 ]; then
    echo -e "\n\033[32m[OK]\033[0m Cache cleared successfully!"
else
    echo -e "\n\033[31m[GAGAL]\033[0m Tidak bisa drop cache."
    echo "   Jalankan sebagai root dan pastikan /proc/sys/vm/drop_caches writable."
    echo "   (Di container/LXC, drop_caches biasanya diblokir — ini normal.)"
fi
echo -e "\nMemory status:\n"
free -h
sleep 5
menu
