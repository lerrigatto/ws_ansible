#!/usr/bin/env bash
# Transmission: allow RPC from localhost, the new LAN and the tailnet.
# The daemon rewrites settings.json on exit, so it must be stopped before editing.
source "$(dirname "$0")/lib.sh"
require_root

SETTINGS=/etc/transmission-daemon/settings.json
WHITELIST='127.0.0.1,::1,10.0.0.*,100.*.*.*'

log "transmission rpc-whitelist"
systemctl stop transmission-daemon
backup "$SETTINGS"
sed -i -E "s|(\"rpc-whitelist\": *)\"[^\"]*\"|\1\"${WHITELIST}\"|" "$SETTINGS"
grep '"rpc-whitelist"' "$SETTINGS"
systemctl start transmission-daemon
systemctl is-active transmission-daemon
