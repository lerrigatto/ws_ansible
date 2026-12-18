#!/usr/bin/env bash
# eno2: drop the old static 192.168.2.2/24 VPN-tunnel config, configure DHCP, and
# leave the interface DOWN (not brought up at boot). Enable it when needed, e.g.
# from the iLO console:   sudo ifup eno2      (and `sudo ifdown eno2` to undo)
#
# eno2 is cabled to the same LAN as eno1 (10.0.0.0/24), so DHCP would hand it a
# second 10.0.0.x address plus the router as gateway. To keep eno1 primary when
# eno2 is up:
#   - a dhclient enter hook drops the gateway (and classless routes) offered on eno2
#   - its connected route gets metric 200, so LAN traffic keeps leaving via eno1
#   - arp_ignore/arp_announce stop each NIC answering ARP for the other's address
# Only eno2 is touched; your SSH session on eno1 is not affected.
source "$(dirname "$0")/lib.sh"
require_root

IFACES=/etc/network/interfaces
HOOK=/etc/dhcp/dhclient-enter-hooks.d/eno2-no-gateway
SYSCTL=/etc/sysctl.d/90-multihome-arp.conf

log "take eno2 down (old static config)"
ifdown --force eno2 2>/dev/null || true
ip -4 addr flush dev eno2
ip link set eno2 down

log "interfaces: eno2 -> dhcp, not started at boot"
backup "$IFACES"
# Replace the eno2 stanza (static or a previous run's dhcp one).
python3 - "$IFACES" <<'PY'
import re, sys
path = sys.argv[1]
text = open(path).read()
stanza = (
    "# Secondary NIC, same LAN as eno1. Disabled by default: no auto/allow-hotplug.\n"
    "# Enable with `ifup eno2`. DHCP without a gateway\n"
    "# (see /etc/dhcp/dhclient-enter-hooks.d/eno2-no-gateway).\n"
    "iface eno2 inet dhcp\n"
    "\tmetric 200\n"
)
pattern = re.compile(
    # Comment lines directly above the stanza belong to it (blank line separates others).
    r"(?m)^(?:#.*\n)*"
    r"(?:auto eno2\n)?(?:allow-hotplug eno2\n)?iface eno2 inet \w+\n(?:[ \t]+.*\n?)*"
)
new, n = pattern.subn(stanza, text)
if n != 1:
    sys.exit(f"expected exactly one eno2 stanza, found {n}")
if re.search(r"(?m)^(auto|allow-hotplug)\b.*\beno2\b", new):
    sys.exit("eno2 still listed in an auto/allow-hotplug line, fix by hand")
open(path, "w").write(new)
PY
sed -n '/eno2/,$p' "$IFACES"

log "dhclient hook: no gateway on eno2"
cat > "$HOOK" <<'HOOKEOF'
# Sourced by dhclient-script. eno2 shares the LAN with eno1; keep the default
# route on eno1 by ignoring routers and classless routes offered on eno2.
if [ "$interface" = "eno2" ]; then
	unset new_routers
	unset new_rfc3442_classless_static_routes
fi
HOOKEOF
chmod 0644 "$HOOK"

log "sysctl: ARP behaviour for two NICs on one subnet"
cat > "$SYSCTL" <<'SYSEOF'
# Two NICs on the same subnet (eno1 static, eno2 DHCP when enabled): only answer
# ARP for an address on the interface that owns it, and use it as ARP source.
net.ipv4.conf.all.arp_ignore = 1
net.ipv4.conf.all.arp_announce = 2
SYSEOF
sysctl -p "$SYSCTL"

systemctl reset-failed networking ifup@eno2 2>/dev/null || true
ip -br link show dev eno2
ip route
