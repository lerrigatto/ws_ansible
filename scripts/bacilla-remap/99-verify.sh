#!/usr/bin/env bash
# Read-only checks after the fixes. Run with sudo for the full grep.
set -uo pipefail

echo "==> leftover 192.168.1.x references"
grep -rIn '192\.168\.1\.' \
  /etc/systemd/system/homepage.service /opt/homepage/config/services.yaml \
  /etc/transmission-daemon/settings.json /etc/exports /opt/scripts 2>/dev/null \
  | grep -v '\.bak\.' || echo "  none"
# Uses each app's API (never sqlite: opening a live DB as another user can leave
# -wal/-shm files the app then cannot write).
declare -A PORTS=([sonarr]=8989 [radarr]=7878 [prowlarr]=9696)
declare -A APIV=([sonarr]=v3 [radarr]=v3 [prowlarr]=v1)
api() { # app path
  local key; key=$(grep -oP '(?<=<ApiKey>)[^<]+' "/var/lib/$1/config.xml")
  curl -fsS -H "X-Api-Key: $key" "http://localhost:${PORTS[$1]}/api/${APIV[$1]}/$2"
}
for app in sonarr radarr prowlarr; do
  hosts=$(api "$app" downloadclient \
    | python3 -c 'import json,sys; print(", ".join(f["value"] for c in json.load(sys.stdin) for f in c["fields"] if f["name"]=="host"))' 2>&1)
  echo "  $app download client host(s): $hosts"
done

echo "==> failed units"
systemctl --failed --no-legend || true

echo "==> HTTP checks"
for port in 80 8096 4533 8989 7878 9696 8191; do
  code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "http://10.0.0.100:${port}/")
  echo "  :$port -> $code"
done
code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "http://localhost:9091/transmission/rpc")
echo "  transmission rpc (localhost) -> $code (401/409 = reachable; 403 = blocked by rpc-whitelist)"

echo "==> NFS exports"
/usr/sbin/showmount -e localhost 2>/dev/null || echo "  showmount not available"

echo "==> k3s-node: $(systemctl is-enabled k3s-node 2>&1) / $(systemctl is-active k3s-node 2>&1)"
echo "==> prowlarr apps: $(api prowlarr applications | python3 -c 'import json,sys; print(", ".join(a["name"] for a in json.load(sys.stdin)))' 2>&1)"
echo "==> *arr files not owned by their app:"
find /var/lib/{sonarr,radarr,prowlarr} -maxdepth 1 \( ! -user sonarr ! -user radarr ! -user prowlarr \) -printf '  %u %p\n' 2>/dev/null | grep . || echo "  none"
echo "==> eno2: $(ip -br link show dev eno2)"
echo "==> default route(s):"; ip route show default
echo "==> nftables tables: $(/usr/sbin/nft list tables 2>/dev/null | tr '\n' ' ' || echo 'needs root')"
echo "==> forwarding: ipv4=$(cat /proc/sys/net/ipv4/ip_forward) ipv6=$(cat /proc/sys/net/ipv6/conf/all/forwarding)"
