#!/usr/bin/env bash
# Disable IP forwarding. It was enabled by /etc/sysctl.d/99-tailscale.conf, which is
# only needed for a Tailscale subnet router / exit node; bacilla is neither, and the
# eno2 VPN tunnel it routed for is gone.
source "$(dirname "$0")/lib.sh"
require_root

CONF=/etc/sysctl.d/99-tailscale.conf

log "ip forwarding"
if [[ -f $CONF ]]; then
  backup "$CONF"
  rm -f "$CONF"
  echo "  removed $CONF"
fi
if grep -rqsE '^\s*net\.ipv(4\.ip_forward|6\.conf\.all\.forwarding)\s*=\s*1' /etc/sysctl.conf /etc/sysctl.d/; then
  echo "  WARNING: forwarding still enabled elsewhere:" >&2
  grep -rnE '^\s*net\.ipv(4\.ip_forward|6\.conf\.all\.forwarding)\s*=\s*1' /etc/sysctl.conf /etc/sysctl.d/ >&2
fi
sysctl -w net.ipv4.ip_forward=0 net.ipv6.conf.all.forwarding=0
