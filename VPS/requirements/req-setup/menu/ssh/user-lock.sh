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
read -p "Input Username you want to lock: " username
# Dulu `egrep "^$username"`: prefix-match (budi cocok dengan budi2) dan
# regex dari input user. Juga tanpa guard, "root" bisa dikunci/dibuka.
if ! [[ "$username" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; then
    echo "Username tidak valid."
    exit 1
fi
if getent passwd "$username" >/dev/null 2>&1 && [ "$username" != "root" ]; then
# proses mengganti passwordnya
passwd -l "$username"
clear
  echo " "
  echo " "
  echo " "
  echo "-----------------------------------------------"
  echo -e "Username ${blue}$username${NC} successfully ${red}LOCKED!${NC}."
  echo -e "Access Login to username ${blue}$username${NC} has been locked."
  echo "-----------------------------------------------"
else
echo "Username not found on your server."
    exit 1
fi
