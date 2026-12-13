# Virtual-Private-Server — VPS Setup

Installer & panel VPS (SSH/OpenVPN/Xray/SlowDNS) milik **MrZodoxVpython**.

## Instalasi

```bash
sysctl -w net.ipv6.conf.all.disable_ipv6=1
sysctl -w net.ipv6.conf.default.disable_ipv6=1
apt update
apt install -y bzip2 gzip coreutils screen curl unzip
wget https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/install-setup.sh
chmod +x install-setup.sh
screen -S setup ./install-setup.sh
```

## Update

```bash
wget https://raw.githubusercontent.com/MrZodoxVpython/Virtual-Private-Server/main/VPS/update.sh
chmod +x update.sh
./update.sh --check   # dry-run, lihat file yang akan berubah
./update.sh           # terapkan (dengan backup + rollback.sh)
```

## Kredensial (WAJIB dibaca)

Repo ini **tidak** menyimpan kredensial. Script membaca dari environment
atau file lokal `chmod 600`:

| Kebutuhan | Environment | File fallback |
|---|---|---|
| Cloudflare API token (acme) | `CF_Token` | `/etc/xray/.cf_token` |
| Cloudflare global key (DNS) | `CF_ID`, `CF_KEY` | `/etc/xray/.cf_id`, `/etc/xray/.cf_key` |
| Telegram bot | `TELEGRAM_BOT_TOKEN`, `TELEGRAM_CHAT_ID` | `/etc/xray/.telegram` |
| ipinfo (opsional) | `IPINFO_TOKEN` | `/etc/xray/.ipinfo_token` |

## Lisensi akses (`ipmini`)

Daftar IP berlisensi di-cache 24 jam di `/etc/xray/ipmini`.
Tambahan lokal (tidak akan tertimpa update): `/etc/xray/ipmini.local`
dengan format yang sama:

```
### 203.0.113.10 nama-vps 2030-01-01 allowed
```

## OpenVPN

`vpn.sh` sekarang **membuat PKI sendiri** (easy-rsa) saat instalasi.
Tidak ada CA/private key di repo. Client cert dibuat di server:

```bash
cd /etc/openvpn/server/easy-rsa
./easyrsa --batch build-client-full NAMA nopass
```

## Keamanan

- `.gitignore` memblokir `.env`, `*.key`, `*.pem`, `*.zip`, `*.swp`
- `.vscode/` dan `public/fonts/*.woff2` diblokir (vektor supply-chain)
- autocommit service **nonaktif** secara default
- `history -c` dihapus dari installer (jejak audit dipertahankan)
