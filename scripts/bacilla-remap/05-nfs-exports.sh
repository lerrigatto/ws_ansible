#!/usr/bin/env bash
# NFS: export /backup/media to the new LAN instead of 192.168.1.0/24.
source "$(dirname "$0")/lib.sh"
require_root

EXPORTS=/etc/exports

log "nfs exports"
backup "$EXPORTS"
sed -i 's|192\.168\.1\.0/24|10.0.0.0/24|g' "$EXPORTS"
grep -v '^\s*#' "$EXPORTS" | grep -v '^\s*$'
exportfs -ra
exportfs -v
