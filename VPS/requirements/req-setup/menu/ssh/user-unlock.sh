#!/bin/bash
#benjamin-dev

red='\e[1;31m'
green='\e[1;32m'
blue='\e[1;34m'
NC='\e[0m'
clear
echo " "
echo " "
echo " "
read -p "Input USERNAME to unlock: " username
# Dulu `egrep "^$username"`: prefix-match (budi cocok dengan budi2) dan
# regex dari input user. Juga tanpa guard, "root" bisa dikunci/dibuka.
if ! [[ "$username" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; then
    echo "Username tidak valid."
    exit 1
fi
if getent passwd "$username" >/dev/null 2>&1 && [ "$username" != "root" ]; then
# proses mengganti passwordnya
passwd -u "$username"
clear
  echo " "
  echo " "
  echo " "
  echo "-------------------------------------------"
  echo -e "Username ${blue}$username${NC} successfully ${green}UNLOCKED${NC}."
  echo -e "Access for Username ${blue}$username${NC} has been restored"
  echo "-------------------------------------------"
else
echo " "
echo -e "Username ${red}$username${NC} not found in your server."
echo " "    
	exit 1
fi
