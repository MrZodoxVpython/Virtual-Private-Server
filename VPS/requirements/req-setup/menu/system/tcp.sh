#!/usr/bin/env bash

PATH=/bin:/sbin:/usr/bin:/usr/sbin:/usr/local/bin:/usr/local/sbin:~/bin
export PATH

#=================================================
#	System Required: CentOS 6/7,Debian 8/9,Ubuntu 16+
#	Description: BBR+BBRmagic version+BBRplus+Lotserver
#	Version: 1.4.0
#	Author: 千影,cx9208
#	Blog: https://www.939.me/
#   推荐使用5.5以上内核直接开启的bbr速度最佳
#=================================================

sh_ver="1.4.0"
github="https://raw.githubusercontent.com/chiakge/Linux-NetSpeed/master"

Green_font_prefix="\033[32m" && Red_font_prefix="\033[31m" && Green_background_prefix="\033[42;37m" && Red_background_prefix="\033[41;37m" && Font_color_suffix="\033[0m"
Info="${Green_font_prefix}[info]${Font_color_suffix}"
# BUG LAMA: blok detele_kernel memakai ${NC} padahal NC tidak pernah
# didefinisikan -> yang tercetak literal kosong. Samakan dengan suffix warna.
NC="${Font_color_suffix}"

# --- fetch_run: unduh script lalu jalankan, dengan verifikasi (fail-closed) ---
# Dulu: `bash <(wget -qO- URL)` -> kalau 404, bash mengeksekusi HTML error.
fetch_run() {
	local url="$1"; shift
	local tmp
	tmp="$(mktemp)" || return 1
	if ! curl -fsSL --connect-timeout 10 --max-time 120 -o "$tmp" "$url"; then
		echo -e "${Red_font_prefix}[error]${Font_color_suffix} Gagal unduh: $url" >&2
		rm -f "$tmp"; return 1
	fi
	if [ ! -s "$tmp" ] || head -c 200 "$tmp" | grep -qiE '<!doctype|<html|404: not found'; then
		echo -e "${Red_font_prefix}[error]${Font_color_suffix} Respons tidak valid: $url" >&2
		rm -f "$tmp"; return 1
	fi
	if ! bash -n "$tmp" 2>/dev/null; then
		echo -e "${Red_font_prefix}[error]${Font_color_suffix} Syntax error: $url" >&2
		rm -f "$tmp"; return 1
	fi
	bash "$tmp" "$@"
	local rc=$?
	rm -f "$tmp"
	return $rc
}

Error="${Red_font_prefix}[error]${Font_color_suffix}"
Tip="${Green_font_prefix}[note]${Font_color_suffix}"

# Setel nilai sysctl secara IDEMPOTEN.
# BUG LAMA: semua fungsi akselerasi di bawah memakai `echo ... >> /etc/sysctl.conf`.
# Setiap kali user memilih opsi (dan tiap kali remove_all -> startbbr dipanggil),
# baris yang sama ditambahkan lagi. Karena sysctl memakai nilai TERAKHIR,
# hasil akhir bergantung pada urutan append, bukan pada pilihan terakhir, dan
# `sysctl -p` mencetak puluhan baris duplikat.
sysctl_set() {
	local key="$1" val="$2" file="/etc/sysctl.conf"
	local re_key="${key//./\\.}"
	touch "$file"
	if grep -qE "^[[:space:]]*${re_key}[[:space:]]*=" "$file"; then
		sed -i -E "s|^[[:space:]]*${re_key}[[:space:]]*=.*|${key}=${val}|" "$file"
	else
		printf '%s=%s\n' "$key" "$val" >> "$file"
	fi
}

#安装BBR内核
installbbr(){
	# ---------------------------------------------------------------------
	# PERINGATAN: fungsi ini memasang kernel 4.11.8 (rilis 2017, EOL) beserta
	# libssl1.1 dari Debian 10. Kernel EOL tidak menerima patch keamanan dan
	# bisa saja tidak kompatibel dengan driver/CPU/VPS modern.
	#
	# BBR sudah menjadi bagian kernel Linux sejak 4.9. Di Debian/Ubuntu modern
	# (kernel 5.x/6.x) TIDAK PERLU memasang kernel kustom: cukup pilih opsi
	# "启用BBR" (startbbr) yang hanya menulis sysctl.
	# ---------------------------------------------------------------------
	if [ "${ALLOW_LEGACY_KERNEL:-0}" != "1" ]; then
		echo -e "${Red_font_prefix}[error]${Font_color_suffix} Pemasangan kernel legacy 4.11.8 dinonaktifkan."
		echo -e "${Tip} Kernel ini EOL (2017) dan tidak lagi menerima patch keamanan."
		echo -e "${Tip} Gunakan menu '启用BBR' (BBR bawaan kernel) — cukup, tanpa ganti kernel."
		echo -e "${Tip} Bila Anda benar-benar butuh kernel ini, jalankan:"
		echo -e "      ALLOW_LEGACY_KERNEL=1 $0"
		read -rp "Ketik LEGACY untuk tetap melanjutkan, atau Enter untuk batal: " _lg
		[ "$_lg" = "LEGACY" ] || { echo -e "${Tip} Dibatalkan."; return 1; }
	fi

	kernel_version="4.11.8"
	if [[ "${release}" == "centos" ]]; then
		rpm --import ${github}/bbr/${release}/RPM-GPG-KEY-elrepo.org
		yum install -y ${github}/bbr/${release}/${version}/${bit}/kernel-ml-${kernel_version}.rpm
		yum remove -y kernel-headers
		yum install -y ${github}/bbr/${release}/${version}/${bit}/kernel-ml-headers-${kernel_version}.rpm
		yum install -y ${github}/bbr/${release}/${version}/${bit}/kernel-ml-devel-${kernel_version}.rpm
	elif [[ "${release}" == "debian" || "${release}" == "ubuntu" ]]; then
		rm -rf bbr && mkdir -p bbr && cd bbr || return 1
		# Unduh ke file lokal, verifikasi dulu, baru dpkg.
		# Dulu: `wget` tanpa cek -> kalau 404, dpkg -i gagal separuh jalan
		# dan kernel bisa tertinggal dalam kondisi tidak konsisten.
		_debs=(
			"https://security.debian.org/debian-security/pool/updates/main/o/openssl/libssl1.1_1.1.1d-0+deb10u2_amd64.deb"
			"${github}/bbr/debian-ubuntu/linux-headers-${kernel_version}-all.deb"
			"${github}/bbr/debian-ubuntu/${bit}/linux-headers-${kernel_version}.deb"
			"${github}/bbr/debian-ubuntu/${bit}/linux-image-${kernel_version}.deb"
		)
		_ok=1
		for _u in "${_debs[@]}"; do
			_f="$(basename "$_u")"
			if ! curl -fsSL --connect-timeout 15 --max-time 300 -o "$_f" "$_u"; then
				echo -e "${Red_font_prefix}[error]${Font_color_suffix} Gagal unduh $_f" >&2
				_ok=0; break
			fi
			# paket .deb adalah arsip ar -> magic "!<arch>"
			if ! head -c 7 "$_f" | grep -q '!<arch>'; then
				echo -e "${Red_font_prefix}[error]${Font_color_suffix} $_f bukan .deb valid" >&2
				_ok=0; break
			fi
		done
		if [ "$_ok" -ne 1 ]; then
			echo -e "${Red_font_prefix}[error]${Font_color_suffix} Instalasi kernel dibatalkan (unduhan gagal)." >&2
			cd .. && rm -rf bbr
			return 1
		fi

		for _f in libssl1.1_1.1.1d-0+deb10u2_amd64.deb \
		          "linux-headers-${kernel_version}-all.deb" \
		          "linux-headers-${kernel_version}.deb" \
		          "linux-image-${kernel_version}.deb"; do
			dpkg -i "$_f" || { echo -e "${Red_font_prefix}[error]${Font_color_suffix} dpkg gagal: $_f" >&2; }
		done
		cd .. && rm -rf bbr
	fi
	detele_kernel
	BBR_grub
	echo -e "${Tip} After restarting the VPS, please re-run the script to enable${Red_font_prefix}BBR/BBR magic revision${Font_color_suffix}"
	stty erase '^H' && read -p "You need to restart the VPS before you can start the BBR/BBR magic revision. Do you want to restart now? ? [Y/n] :" yn
	[ -z "${yn}" ] && yn="y"
	if [[ $yn == [Yy] ]]; then
		echo -e "${Info} VPS restarting..."
		reboot
	fi
}

#安装BBRplus内核
installbbrplus(){
	kernel_version="4.14.129-bbrplus"
	if [[ "${release}" == "centos" ]]; then
		wget -N ${github}/bbrplus/${release}/${version}/kernel-${kernel_version}.rpm
		yum install -y kernel-${kernel_version}.rpm
		rm -f kernel-${kernel_version}.rpm
		kernel_version="4.14.129_bbrplus" #fix a bug
	elif [[ "${release}" == "debian" || "${release}" == "ubuntu" ]]; then
		mkdir bbrplus && cd bbrplus
		# Verifikasi unduhan: dulu `wget -N` tanpa cek, lalu `dpkg -i` pada file
		# yang tidak ada / berisi halaman 404 -> kernel TIDAK terpasang tapi
		# script tetap mencetak "started successfully".
		if ! wget -N ${github}/bbrplus/debian-ubuntu/${bit}/linux-headers-${kernel_version}.deb \
		   || ! wget -N ${github}/bbrplus/debian-ubuntu/${bit}/linux-image-${kernel_version}.deb; then
			echo -e "${Error}Gagal mengunduh paket kernel BBRplus."
			cd .. && rm -rf bbrplus
			return 1
		fi
		dpkg -i linux-headers-${kernel_version}.deb || { echo -e "${Error}headers gagal dipasang"; cd .. && rm -rf bbrplus; return 1; }
		dpkg -i linux-image-${kernel_version}.deb   || { echo -e "${Error}image gagal dipasang";   cd .. && rm -rf bbrplus; return 1; }
		cd .. && rm -rf bbrplus
	fi
	detele_kernel
	BBR_grub
	echo -e "${Tip} After restarting the VPS, please re-run the script to enable${Red_font_prefix}BBRplus${Font_color_suffix}"
	stty erase '^H' && read -p "You need to restart the VPS before you can start BBRplus. Do you want to restart now? ? [Y/n] :" yn
	[ -z "${yn}" ] && yn="y"
	if [[ $yn == [Yy] ]]; then
		echo -e "${Info} VPS restarting..."
		reboot
	fi
}

#安装Lotserver内核
installlot(){
	if [[ "${release}" == "centos" ]]; then
		rpm --import ${github}/lotserver/${release}/RPM-GPG-KEY-elrepo.org
		yum remove -y kernel-firmware
		yum install -y ${github}/lotserver/${release}/${version}/${bit}/kernel-firmware-${kernel_version}.rpm
		yum install -y ${github}/lotserver/${release}/${version}/${bit}/kernel-${kernel_version}.rpm
		yum remove -y kernel-headers
		yum install -y ${github}/lotserver/${release}/${version}/${bit}/kernel-headers-${kernel_version}.rpm
		yum install -y ${github}/lotserver/${release}/${version}/${bit}/kernel-devel-${kernel_version}.rpm
	elif [[ "${release}" == "ubuntu" ]]; then
		fetch_run "${github}/Debian_Kernel.sh"
	elif [[ "${release}" == "debian" ]]; then
		fetch_run "${github}/Debian_Kernel.sh"
	fi
	detele_kernel
	BBR_grub
	echo -e "${Tip} After restarting the VPS, please re-run the script to enable${Red_font_prefix}Lotserver${Font_color_suffix}"
	stty erase '^H' && read -p "The lotserver needs to be restarted after restarting the VPS. Do you want to restart it now? ? [Y/n] :" yn
	[ -z "${yn}" ] && yn="y"
	if [[ $yn == [Yy] ]]; then
		echo -e "${Info} VPS restarting..."
		reboot
	fi
}

#启用BBR
startbbr(){
	remove_all
	if [[ `echo ${kernel_version} | awk -F'.' '{print $1}'` -ge "5" ]]; then
		sysctl_set net.core.default_qdisc cake
	else
		sysctl_set net.core.default_qdisc fq
	fi
	sysctl_set net.ipv4.tcp_congestion_control bbr
	sysctl -p >/dev/null
	echo -e "${Info}BBR started successfully!"
}

#启用BBRplus
startbbrplus(){
	remove_all
	sysctl_set net.core.default_qdisc fq
	sysctl_set net.ipv4.tcp_congestion_control bbrplus
	sysctl -p >/dev/null
	echo -e "${Info}BBRplus started successfully!"
}

#编译并启用BBR魔改
startbbrmod(){
	remove_all
	if [[ "${release}" == "centos" ]]; then
		yum install -y make gcc
		mkdir bbrmod && cd bbrmod
		if ! wget -N ${github}/bbr/tcp_tsunami.c || [ ! -s tcp_tsunami.c ]; then
			echo -e "${Error}Gagal mengunduh tcp_tsunami.c"
			cd .. && rm -rf bbrmod
			return 1
		fi
		echo "obj-m:=tcp_tsunami.o" > Makefile
		make -C /lib/modules/$(uname -r)/build M=`pwd` modules CC=/usr/bin/gcc
		chmod +x ./tcp_tsunami.ko
		cp -rf ./tcp_tsunami.ko /lib/modules/$(uname -r)/kernel/net/ipv4
		insmod tcp_tsunami.ko
		depmod -a
	else
		apt-get update
		if [[ "${release}" == "ubuntu" && "${version}" = "14" ]]; then
			apt-get -y install build-essential
			apt-get -y install software-properties-common
			add-apt-repository ppa:ubuntu-toolchain-r/test -y
			apt-get update
		fi
		apt-get -y install make gcc
		mkdir bbrmod && cd bbrmod
		if ! wget -N ${github}/bbr/tcp_tsunami.c || [ ! -s tcp_tsunami.c ]; then
			echo -e "${Error}Gagal mengunduh tcp_tsunami.c"
			cd .. && rm -rf bbrmod
			return 1
		fi
		echo "obj-m:=tcp_tsunami.o" > Makefile
		ln -sf /usr/bin/gcc /usr/bin/gcc-4.9
		make -C /lib/modules/$(uname -r)/build M=`pwd` modules CC=/usr/bin/gcc-4.9
		install tcp_tsunami.ko /lib/modules/$(uname -r)/kernel
		cp -rf ./tcp_tsunami.ko /lib/modules/$(uname -r)/kernel/net/ipv4
		depmod -a
	fi
	

	sysctl_set net.core.default_qdisc fq
	sysctl_set net.ipv4.tcp_congestion_control tsunami
	sysctl -p >/dev/null
    cd .. && rm -rf bbrmod
	echo -e "${Info}The modified version of BBR started successfully!"
}

#编译并启用BBR魔改
startbbrmod_nanqinlang(){
	remove_all
	if [[ "${release}" == "centos" ]]; then
		yum install -y make gcc
		mkdir bbrmod && cd bbrmod
		if ! wget -N https://raw.githubusercontent.com/chiakge/Linux-NetSpeed/master/bbr/centos/tcp_nanqinlang.c \
		   || [ ! -s tcp_nanqinlang.c ]; then
			echo -e "${Error}Gagal mengunduh tcp_nanqinlang.c"
			cd .. && rm -rf bbrmod
			return 1
		fi
		echo "obj-m := tcp_nanqinlang.o" > Makefile
		make -C /lib/modules/$(uname -r)/build M=`pwd` modules CC=/usr/bin/gcc
		chmod +x ./tcp_nanqinlang.ko
		cp -rf ./tcp_nanqinlang.ko /lib/modules/$(uname -r)/kernel/net/ipv4
		insmod tcp_nanqinlang.ko
		depmod -a
	else
		apt-get update
		if [[ "${release}" == "ubuntu" && "${version}" = "14" ]]; then
			apt-get -y install build-essential
			apt-get -y install software-properties-common
			add-apt-repository ppa:ubuntu-toolchain-r/test -y
			apt-get update
		fi
		apt-get -y install make gcc-4.9
		mkdir bbrmod && cd bbrmod
		if ! wget -N https://raw.githubusercontent.com/chiakge/Linux-NetSpeed/master/bbr/tcp_nanqinlang.c \
		   || [ ! -s tcp_nanqinlang.c ]; then
			echo -e "${Error}Gagal mengunduh tcp_nanqinlang.c"
			cd .. && rm -rf bbrmod
			return 1
		fi
		echo "obj-m := tcp_nanqinlang.o" > Makefile
		make -C /lib/modules/$(uname -r)/build M=`pwd` modules CC=/usr/bin/gcc-4.9
		install tcp_nanqinlang.ko /lib/modules/$(uname -r)/kernel
		cp -rf ./tcp_nanqinlang.ko /lib/modules/$(uname -r)/kernel/net/ipv4
		depmod -a
	fi
	

	sysctl_set net.core.default_qdisc fq
	sysctl_set net.ipv4.tcp_congestion_control nanqinlang
	sysctl -p >/dev/null
	echo -e "${Info}The modified version of BBR started successfully！"
}

#启用Lotserver
startlotserver(){
	remove_all
	if [[ "${release}" == "centos" ]]; then
		yum install ethtool
	else
		apt-get update
		apt-get install ethtool
	fi
	fetch_run https://raw.githubusercontent.com/chiakge/lotServer/master/Install.sh install
	sed -i '/advinacc/d' /appex/etc/config
	sed -i '/maxmode/d' /appex/etc/config
	echo -e "advinacc=\"1\"
maxmode=\"1\"">>/appex/etc/config
	/appex/bin/lotServer.sh restart
	start_menu
}

#卸载全部加速
remove_all(){
	rm -rf bbrmod
	sed -i '/net.core.default_qdisc/d' /etc/sysctl.conf
  sed -i '/net.ipv4.tcp_congestion_control/d' /etc/sysctl.conf
  sed -i '/fs.file-max/d' /etc/sysctl.conf
	sed -i '/net.core.rmem_default/d' /etc/sysctl.conf
	sed -i '/net.core.wmem_default/d' /etc/sysctl.conf
	sed -i '/net.core.somaxconn/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_syncookies/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_tw_reuse/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_tw_recycle/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_fin_timeout/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_keepalive_time/d' /etc/sysctl.conf
	sed -i '/net.ipv4.ip_local_port_range/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_max_tw_buckets/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_rmem/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_wmem/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_mtu_probing/d' /etc/sysctl.conf
	# JANGAN hapus net.ipv4.ip_forward: itu bukan setting akselerasi TCP,
	# melainkan syarat routing OpenVPN/WireGuard. Dulu ikut terhapus oleh
	# remove_all() dan startbbr() tidak menambahkannya lagi -> setelah reboot
	# ip_forward=0 dan semua client VPN tidak bisa meneruskan paket.
	grep -q '^net.ipv4.ip_forward' /etc/sysctl.conf || echo "net.ipv4.ip_forward = 1" >> /etc/sysctl.conf
	sed -i '/fs.inotify.max_user_instances/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_syncookies/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_fin_timeout/d' /etc/sysctl.conf
	sed -i '/net.ipv4.route.gc_timeout/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_synack_retries/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_syn_retries/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_timestamps/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_max_orphans/d' /etc/sysctl.conf
	sed -i '/net.core.rmem_max/d' /etc/sysctl.conf
	sed -i '/net.core.wmem_max/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_max_syn_backlog/d' /etc/sysctl.conf
	sed -i '/net.core.netdev_max_backlog/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_slow_start_after_idle/d' /etc/sysctl.conf
	# net.ipv4.ip_forward TIDAK dihapus (syarat routing VPN, lihat catatan di atas)
	if [[ -e /appex/bin/lotServer.sh ]]; then
		fetch_run https://github.com/MoeClub/lotServer/raw/master/Install.sh uninstall
	fi
	clear
	echo -e "${Info}:Clearing is accelerated to completion."
	sleep 1s
}

#优化系统配置
optimizing_system(){
	sed -i '/fs.file-max/d' /etc/sysctl.conf
	sed -i '/fs.inotify.max_user_instances/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_tw_reuse/d' /etc/sysctl.conf
	sed -i '/net.ipv4.ip_local_port_range/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_rmem/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_wmem/d' /etc/sysctl.conf
	sed -i '/net.core.somaxconn/d' /etc/sysctl.conf
	sed -i '/net.core.rmem_max/d' /etc/sysctl.conf
	sed -i '/net.core.wmem_max/d' /etc/sysctl.conf
	sed -i '/net.core.wmem_default/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_max_tw_buckets/d' /etc/sysctl.conf
	sed -i '/net.ipv4.tcp_max_syn_backlog/d' /etc/sysctl.conf
	sed -i '/net.core.netdev_max_backlog/d' /etc/sysctl.conf
 	sed -i '/net.ipv4.tcp_slow_start_after_idle/d' /etc/sysctl.conf
	# ip_forward dihapus di sini HANYA karena blok di bawah menuliskannya lagi
	# (net.ipv4.ip_forward = 1). Jangan hapus baris ini tanpa memastikan itu.
	sed -i '/net.ipv4.ip_forward/d' /etc/sysctl.conf
	echo "fs.file-max = 1000000
fs.inotify.max_user_instances = 8192
net.ipv4.tcp_tw_reuse = 1
net.ipv4.ip_local_port_range = 1024 65535
net.ipv4.tcp_rmem = 16384 262144 8388608
net.ipv4.tcp_wmem = 32768 524288 16777216
net.core.somaxconn = 8192
net.core.rmem_max = 16777216
net.core.wmem_max = 16777216
net.core.wmem_default = 2097152
net.ipv4.tcp_max_tw_buckets = 5000
net.ipv4.tcp_max_syn_backlog = 10240
net.core.netdev_max_backlog = 10240
net.ipv4.tcp_slow_start_after_idle = 0
# forward ipv4
net.ipv4.ip_forward = 1">>/etc/sysctl.conf
	sysctl -p
	# Dulu: menimpa TOTAL /etc/security/limits.conf -> aturan bawaan sistem
	# (termasuk limit untuk service) hilang. Sekarang pakai drop-in.
	cat > /etc/security/limits.d/99-vpn-nofile.conf <<'LIMEOF'
*               soft    nofile           1000000
*               hard    nofile          1000000
LIMEOF
	chmod 644 /etc/security/limits.d/99-vpn-nofile.conf
	# idempoten: jangan append ulimit berulang ke /etc/profile
	grep -q 'ulimit -SHn 1000000' /etc/profile || echo "ulimit -SHn 1000000" >> /etc/profile
	read -p "The system optimization configuration needs to be restarted to take effect. Do you want to restart now? ? [Y/n] :" yn
	[ -z "${yn}" ] && yn="y"
	if [[ $yn == [Yy] ]]; then
		echo -e "${Info} VPS restarting..."
		reboot
	fi
}
#更新脚本
Update_Shell(){
	echo -e "The current version is [ ${sh_ver} ]，Start checking the latest version..."
	sh_new_ver=$(wget -qO- "${github}/tcp.sh"|grep 'sh_ver="'|awk -F "=" '{print $NF}'|sed 's/\"//g'|head -1)
	[[ -z ${sh_new_ver} ]] && echo -e "${Error} Failed to check latest version !" && start_menu
	if [[ ${sh_new_ver} != ${sh_ver} ]]; then
		echo -e "new version found[ ${sh_new_ver} ]，Whether to update？[Y/n]"
		read -p "(default: y):" yn
		[[ -z "${yn}" ]] && yn="y"
		if [[ ${yn} == [Yy] ]]; then
			# Verifikasi: dulu `wget -N` lalu langsung `chmod +x` dan mengklaim
			# "updated", padahal kalau unduhan gagal file lama/rusak tetap dipakai.
			if wget -N ${github}/tcp.sh && [ -s tcp.sh ] && bash -n tcp.sh 2>/dev/null; then
				chmod +x tcp.sh
				echo -e "The script has been updated to the latest version[ ${sh_new_ver} ] !"
			else
				echo -e "${Error} Update failed, keeping the current script."
			fi
		else
			echo && echo "	Cancelled..." && echo
		fi
	else
		echo -e "Currently the latest version[ ${sh_new_ver} ] !"
		sleep 5s
	fi
}

#开始菜单
start_menu(){
clear
echo && echo -e " TCP Acceleration One-click installation management script ${Red_font_prefix}[v${sh_ver}]${Font_color_suffix}
  -- just love life | 94ish.me --
  
 ${Green_font_prefix}0.${Font_color_suffix} upgrade script
————————————kernel management————————————
 ${Green_font_prefix}1.${Font_color_suffix} Install the BBR/BBR magic modification kernel
 ${Green_font_prefix}2.${Font_color_suffix} Install the BBRplus version of the kernel
 ${Green_font_prefix}3.${Font_color_suffix} Install the Lotserver (sharp speed) kernel
————————————accelerated management————————————
 ${Green_font_prefix}4.${Font_color_suffix} Use BBR to accelerate
 ${Green_font_prefix}5.${Font_color_suffix} Use BBR magic modification to speed up
 ${Green_font_prefix}6.${Font_color_suffix} Use violent BBR magic modification to speed up (does not support some systems)
 ${Green_font_prefix}7.${Font_color_suffix} Use BBRplus version to speed up
 ${Green_font_prefix}8.${Font_color_suffix} Use Lotserver (sharp speed) to speed up
————————————miscellaneous management————————————
 ${Green_font_prefix}9.${Font_color_suffix} uninstall all acceleration
 ${Green_font_prefix}10.${Font_color_suffix} system configuration optimization
 ${Green_font_prefix}11.${Font_color_suffix} exit script
————————————————————————————————" && echo

	check_status
	if [[ ${kernel_status} == "noinstall" ]]; then
		echo -e "Current status: ${Green_font_prefix} is not installed ${Font_color_suffix} to speed up the kernel ${Red_font_prefix} Please install the kernel ${Font_color_suffix} first"
else
echo -e "Current status: ${Green_font_prefix} ${Font_color_suffix} ${_font_prefix}${kernel_status}${Font_color_suffix} accelerated kernel, ${Green_font_prefix}${run_status}${Font_color_suffix}"
	fi
echo
read -p " Please enter the number [0-11]:" num
case "$num" in
	0)
	Update_Shell
	;;
	1)
	check_sys_bbr
	;;
	2)
	check_sys_bbrplus
	;;
	3)
	check_sys_Lotsever
	;;
	4)
	startbbr
	;;
	5)
	startbbrmod
	;;
	6)
	startbbrmod_nanqinlang
	;;
	7)
	startbbrplus
	;;
	8)
	startlotserver
	;;
	9)
	remove_all
	;;
	10)
	optimizing_system
	;;
	11)
	exit 1
	;;
	*)
	clear
	echo -e "${Error}:Please enter the correct number [0-11]"
	sleep 5s
	start_menu
	;;
esac
}
#############内核管理组件#############

#删除多余内核
detele_kernel(){
	# Kernel yang SEDANG BERJALAN tidak boleh dihapus, apa pun isi
	# ${kernel_version}. Dulu filter hanya mengecualikan 4.11.8; kalau VPS
	# berjalan di kernel lain, semua paket lain (termasuk kernel aktif)
	# ikut di-purge -> sistem tidak bisa boot.
	local running_kver running_pkgs
	running_kver="$(uname -r)"

	if [[ "${release}" == "centos" ]]; then
		running_pkgs="kernel-${running_kver} kernel-core-${running_kver} kernel-modules-${running_kver}"
		local del_list
		del_list="$(rpm -qa 2>/dev/null | grep -E '^kernel(-core|-modules|-devel)?-' \
			| grep -vxF -f <(printf '%s\n' $running_pkgs) \
			| grep -v "${kernel_version}" | grep -v 'noarch' | sort -u)"
		if [ -z "$del_list" ]; then
			echo -e "${Info}Tidak ada kernel lama yang perlu dihapus.${NC}"
			return 0
		fi
		echo -e "Kernel lama yang akan dihapus:"
		printf '  %s\n' $del_list
		local k
		for k in $del_list; do
			echo -e "Uninstalling ${k} ..."
			rpm --nodeps -e "$k" || echo -e "${Error}Gagal menghapus ${k}${NC}"
		done
		echo -e "${Info}Kernel lama selesai dihapus.${NC}"
	elif [[ "${release}" == "debian" || "${release}" == "ubuntu" ]]; then
		# Kecualikan SEMUA paket yang mengandung versi kernel yang sedang
		# berjalan (nama bisa -amd64, -generic, -kvm, dst). Dulu filter hanya
		# membuang paket yang PERSIS sama dengan ${kernel_version}.
		local del_list
		del_list="$(dpkg-query -W -f='${Package}\n' 'linux-image-*' 2>/dev/null \
			| grep -vF "$running_kver" \
			| grep -vF "$kernel_version" \
			| grep -v -- '-dbg$' | grep -v -- '-unsigned$' | sort -u)"
		if [ -z "$del_list" ]; then
			echo -e "${Info}Tidak ada kernel lama yang perlu dihapus.${NC}"
			return 0
		fi
		echo -e "Kernel lama yang akan dihapus:"
		printf '  %s\n' $del_list
		local k
		for k in $del_list; do
			echo -e "Purging ${k} ..."
			apt-get purge -y "$k" || echo -e "${Error}Gagal menghapus ${k}${NC}"
		done
		echo -e "${Info}Kernel lama selesai dihapus.${NC}"
	fi
}

#更新引导
BBR_grub(){
	if [[ "${release}" == "centos" ]]; then
        if [[ ${version} = "6" ]]; then
            if [ ! -f "/boot/grub/grub.conf" ]; then
                echo -e "${Error} /boot/grub/grub.conf not found, please check."
                 exit 1
             fi
             sed -i 's/^default=.*/default=0/g' /boot/grub/grub.conf
         elif [[ ${version} = "7" ]]; then
             if [ ! -f "/boot/grub2/grub.cfg" ]; then
                 echo -e "${Error} /boot/grub2/grub.cfg not found, please check."
                exit 1
            fi
            grub2-set-default 0
        fi
    elif [[ "${release}" == "debian" || "${release}" == "ubuntu" ]]; then
        /usr/sbin/update-grub
    fi
}

#############内核管理组件#############



#############系统检测组件#############

#检查系统
check_sys(){
	if [[ -f /etc/redhat-release ]]; then
		release="centos"
	elif cat /etc/issue | grep -q -E -i "debian"; then
		release="debian"
	elif cat /etc/issue | grep -q -E -i "ubuntu"; then
		release="ubuntu"
	elif cat /etc/issue | grep -q -E -i "centos|red hat|redhat"; then
		release="centos"
	elif cat /proc/version | grep -q -E -i "debian"; then
		release="debian"
	elif cat /proc/version | grep -q -E -i "ubuntu"; then
		release="ubuntu"
	elif cat /proc/version | grep -q -E -i "centos|red hat|redhat"; then
		release="centos"
    fi
}

#检查Linux版本
check_version(){
	if [[ -s /etc/redhat-release ]]; then
		version=`grep -oE  "[0-9.]+" /etc/redhat-release | cut -d . -f 1`
	else
		version=`grep -oE  "[0-9.]+" /etc/issue | cut -d . -f 1`
	fi
	bit=`uname -m`
	if [[ ${bit} = "x86_64" ]]; then
		bit="x64"
	else
		bit="x32"
	fi
}

#检查安装bbr的系统要求
check_sys_bbr(){
	check_version
	if [[ "${release}" == "centos" ]]; then
		if [[ ${version} -ge "6" ]]; then
			installbbr
		else
			echo -e "${Error} BBR kernel does not support the current system ${release} ${version} ${bit} !" && exit 1
fi
elif [[ "${release}" == "debian" ]]; then
if [[ ${version} -ge "8" ]]; then
installbbr
else
echo -e "${Error} BBR kernel does not support the current system ${release} ${version} ${bit} !" && exit 1
fi
elif [[ "${release}" == "ubuntu" ]]; then
if [[ ${version} -ge "14" ]]; then
installbbr
else
echo -e "${Error} BBR kernel does not support the current system ${release} ${version} ${bit} !" && exit 1
fi
else
echo -e "${Error} BBR kernel does not support the current system ${release} ${version} ${bit} !" && exit 1
	fi
}

check_sys_bbrplus(){
	check_version
	if [[ "${release}" == "centos" ]]; then
		if [[ ${version} -ge "6" ]]; then
			installbbrplus
		else
			echo -e "${Error} BBRplus kernel does not support the current system ${release} ${version} ${bit} !" && exit 1
fi
elif [[ "${release}" == "debian" ]]; then
if [[ ${version} -ge "8" ]]; then
installbbrplus
else
echo -e "${Error} BBRplus kernel does not support the current system ${release} ${version} ${bit} !" && exit 1
fi
elif [[ "${release}" == "ubuntu" ]]; then
if [[ ${version} -ge "14" ]]; then
installbbrplus
else
echo -e "${Error} BBRplus kernel does not support the current system ${release} ${version} ${bit} !" && exit 1
fi
else
echo -e "${Error} BBRplus kernel does not support the current system ${release} ${version} ${bit} !" && exit 1
	fi
}


#检查安装Lotsever的系统要求
check_sys_Lotsever(){
	check_version
	if [[ "${release}" == "centos" ]]; then
		if [[ ${version} == "6" ]]; then
			kernel_version="2.6.32-504"
			installlot
		elif [[ ${version} == "7" ]]; then
			yum -y install net-tools
			kernel_version="3.10.0-327"
			installlot
		else
			echo -e "${Error} Lotsever does not support the current system ${release} ${version} ${bit} !" && exit 1
		fi
	elif [[ "${release}" == "debian" ]]; then
		if [[ ${version} = "7" || ${version} = "8" ]]; then
			if [[ ${bit} == "x64" ]]; then
				kernel_version="3.16.0-4"
				installlot
			elif [[ ${bit} == "x32" ]]; then
				kernel_version="3.2.0-4"
				installlot
			fi
		elif [[ ${version} = "9" ]]; then
			if [[ ${bit} == "x64" ]]; then
				kernel_version="4.9.0-4"
				installlot
			fi
		else
			echo -e "${Error} Lotsever does not support the current system ${release} ${version} ${bit} !" && exit 1
		fi
	elif [[ "${release}" == "ubuntu" ]]; then
		if [[ ${version} -ge "12" ]]; then
			if [[ ${bit} == "x64" ]]; then
				kernel_version="4.8.0-36"
				installlot
			elif [[ ${bit} == "x32" ]]; then
				kernel_version="3.13.0-29"
				installlot
			fi
		else
			echo -e "${Error} Lotsever does not support the current system ${release} ${version} ${bit} !" && exit 1
		fi
	else
		echo -e "${Error} Lotsever does not support the current system ${release} ${version} ${bit} !" && exit 1
	fi
}

check_status(){
	kernel_version=`uname -r | awk -F "-" '{print $1}'`
	kernel_version_full=`uname -r`
	if [[ ${kernel_version_full} = "4.14.129-bbrplus" ]]; then
		kernel_status="BBRplus"
	elif [[ ${kernel_version} = "3.10.0" || ${kernel_version} = "3.16.0" || ${kernel_version} = "3.2.0" || ${kernel_version} = "4.8.0" || ${kernel_version} = "3.13.0"  || ${kernel_version} = "2.6.32" || ${kernel_version} = "4.9.0" ]]; then
		kernel_status="Lotserver"
	elif { [[ "$(echo "${kernel_version}" | awk -F'.' '{print $1}')" == "4" ]] \
	       && [[ "$(echo "${kernel_version}" | awk -F'.' '{print $2}')" -ge 9 ]]; } \
	     || [[ "$(echo "${kernel_version}" | awk -F'.' '{print $1}')" -ge 5 ]]; then
		# Kurung kurawal dibuat eksplisit: dulu `A && B || C` mengandalkan
		# precedence kiri-ke-kanan bash. Kebetulan benar, tapi mudah rusak
		# saat diedit.
		kernel_status="BBR"
	else 
		kernel_status="noinstall"
	fi

	if [[ ${kernel_status} == "Lotserver" ]]; then
		if [[ -e /appex/bin/lotServer.sh ]]; then
			run_status=`bash /appex/bin/lotServer.sh status | grep "LotServer" | awk  '{print $3}'`
			if [[ ${run_status} = "running!" ]]; then
				run_status="Start successfully"
			else 
				run_status="Startup failed"
			fi
		else 
			run_status="Acceleration module not installed"
		fi
	elif [[ ${kernel_status} == "BBR" ]]; then
		run_status=`grep "net.ipv4.tcp_congestion_control" /etc/sysctl.conf | awk -F "=" '{gsub("^[ \t]+|[ \t]+$", "", $2);print $2}'`
		if [[ ${run_status} == "bbr" ]]; then
			run_status=`lsmod | grep "bbr" | awk '{print $1}'`
			if [[ ${run_status} == "tcp_bbr" ]]; then
				run_status="BBRStart successfully"
			else 
				run_status="BBRStartup failed"
			fi
		elif [[ ${run_status} == "tsunami" ]]; then
			run_status=`lsmod | grep "tsunami" | awk '{print $1}'`
			if [[ ${run_status} == "tcp_tsunami" ]]; then
				run_status="BBRmagic versionStart successfully"
			else 
				run_status="BBRmagic versionStartup failed"
			fi
		elif [[ ${run_status} == "nanqinlang" ]]; then
			run_status=`lsmod | grep "nanqinlang" | awk '{print $1}'`
			if [[ ${run_status} == "tcp_nanqinlang" ]]; then
				run_status="暴力BBRmagic versionStart successfully"
			else 
				run_status="暴力BBRmagic versionStartup failed"
			fi
		else 
			run_status="Acceleration module not installed"
		fi
	elif [[ ${kernel_status} == "BBRplus" ]]; then
		run_status=`grep "net.ipv4.tcp_congestion_control" /etc/sysctl.conf | awk -F "=" '{gsub("^[ \t]+|[ \t]+$", "", $2);print $2}'`
		if [[ ${run_status} == "bbrplus" ]]; then
			run_status=`lsmod | grep "bbrplus" | awk '{print $1}'`
			if [[ ${run_status} == "tcp_bbrplus" ]]; then
				run_status="BBRplusStart successfully"
			else 
				run_status="BBRplusStartup failed"
			fi
		else 
			run_status="Acceleration module not installed"
		fi
	fi
}

#############系统检测组件#############
check_sys
check_version
[[ ${release} != "debian" ]] && [[ ${release} != "ubuntu" ]] && [[ ${release} != "centos" ]] && echo -e "${Error} 本脚本不支持当前系统 ${release} !" && exit 1
start_menu
