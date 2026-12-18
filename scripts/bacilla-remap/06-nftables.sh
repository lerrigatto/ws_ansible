#!/usr/bin/env bash
# nftables: the current /etc/nftables.conf is an old `nft list ruleset` dump whose
# first line is "-e #!/usr/sbin/nft -f", so nftables.service fails at boot. It also
# carries stale Tailscale chains and the masquerade for the retired eno2 VPN link.
#
# Replace it with the Debian default (flush + empty accept-all filter), load it,
# then restart tailscaled so it recreates its own rules.
source "$(dirname "$0")/lib.sh"
require_root

CONF=/etc/nftables.conf
NEW=$(mktemp)
trap 'rm -f "$NEW"' EXIT

cat > "$NEW" <<'NFT'
#!/usr/sbin/nft -f
# Managed by ~/scripts/06-nftables.sh. Tailscale adds its own rules at runtime.

flush ruleset

table inet filter {
	chain input {
		type filter hook input priority filter; policy accept;
	}
	chain forward {
		type filter hook forward priority filter; policy accept;
	}
	chain output {
		type filter hook output priority filter; policy accept;
	}
}
NFT

log "nftables config"
nft -c -f "$NEW"
backup "$CONF"
install -m 0755 "$NEW" "$CONF"

systemctl reset-failed nftables 2>/dev/null || true
systemctl restart nftables
systemctl is-active nftables

log "tailscaled (recreate its rules after the flush)"
systemctl restart tailscaled
for _ in $(seq 1 15); do
  tailscale status >/dev/null 2>&1 && break
  sleep 1
done
tailscale status | head -1 || true
nft list tables
