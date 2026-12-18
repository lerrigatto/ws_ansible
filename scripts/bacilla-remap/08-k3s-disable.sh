#!/usr/bin/env bash
# k3s agent: stop, disable and mask it. It was stuck "activating" because its server
# (192.168.2.1:6443) is gone. The installer put the unit in /etc/systemd/system,
# which blocks `systemctl mask`, so the unit file (it also holds the join token) is
# moved into the root-only backup dir first. Binaries in /usr/local/bin are kept.
source "$(dirname "$0")/lib.sh"
require_root

UNIT=/etc/systemd/system/k3s-node.service

log "k3s-node"
if [[ $(systemctl is-enabled k3s-node 2>/dev/null) == masked ]]; then
  echo "  already masked"
  exit 0
fi

systemctl disable --now k3s-node 2>/dev/null || true
if [[ -f $UNIT && ! -L $UNIT ]]; then
  backup "$UNIT"
  rm -f "$UNIT"
fi
systemctl daemon-reload
systemctl mask k3s-node
systemctl reset-failed k3s-node 2>/dev/null || true
echo "  k3s-node: $(systemctl is-enabled k3s-node 2>&1) / $(systemctl is-active k3s-node 2>&1)"
if pgrep -f '/usr/local/bin/k3s' >/dev/null; then
  echo "  WARNING: k3s process still running" >&2
fi
