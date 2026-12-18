#!/usr/bin/env bash
# Nightly tracker sync cron script: talk to Transmission on localhost.
# The file is owned by elacava but /opt/scripts is root's, so this runs as root and
# rewrites the file in place (same inode, owner and mode kept).
source "$(dirname "$0")/lib.sh"
require_root

SCRIPT=/opt/scripts/transmission-tracker-sync.sh

log "tracker sync RPC_HOST"
backup "$SCRIPT"
updated=$(sed -E 's|^RPC_HOST=.*|RPC_HOST="localhost:9091"|' "$SCRIPT")
printf '%s\n' "$updated" > "$SCRIPT"
grep '^RPC_HOST=' "$SCRIPT"
ls -l "$SCRIPT"
