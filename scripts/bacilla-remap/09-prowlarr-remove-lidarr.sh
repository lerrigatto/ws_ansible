#!/usr/bin/env bash
# Prowlarr: remove the Lidarr app (localhost:8686); Lidarr is not installed.
# Uses the Prowlarr API so its indexer mappings are cleaned up too.
# First fixes DB file ownership (see fix_arr_owner in lib.sh), else deletes fail
# with "attempt to write a readonly database".
source "$(dirname "$0")/lib.sh"
require_root

API="http://localhost:9696/api/v1"
KEY=$(grep -oP '(?<=<ApiKey>)[^<]+' /var/lib/prowlarr/config.xml)
[[ -n $KEY ]] || { echo "Could not read Prowlarr API key" >&2; exit 1; }

log "*arr data dir ownership"
for app in prowlarr sonarr radarr; do fix_arr_owner "$app"; done
wait_for_api "$API/system/status" "$KEY"

log "prowlarr: Lidarr app"
ids=$(curl -fsS -H "X-Api-Key: $KEY" "$API/applications" \
  | python3 -c 'import json,sys; print(" ".join(str(a["id"]) for a in json.load(sys.stdin) if a.get("implementation")=="Lidarr"))')
if [[ -z $ids ]]; then
  echo "  no Lidarr app configured, nothing to do"
  exit 0
fi
for id in $ids; do
  curl -fsS -X DELETE -H "X-Api-Key: $KEY" "$API/applications/$id"
  echo "  removed application id $id"
done
curl -fsS -H "X-Api-Key: $KEY" "$API/applications" \
  | python3 -c 'import json,sys; print("  remaining apps:", ", ".join(a["name"] for a in json.load(sys.stdin)))'
