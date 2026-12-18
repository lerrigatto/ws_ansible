#!/usr/bin/env bash
# Sonarr / Radarr / Prowlarr: point the Transmission download client at localhost.
# Edits each app's SQLite DB as the app's own user, with the app stopped.
source "$(dirname "$0")/lib.sh"
require_root

for app in sonarr radarr prowlarr; do
  db="/var/lib/${app}/${app}.db"
  log "$app download clients"
  systemctl stop "$app"
  backup "$db"
  sudo -u "$app" sqlite3 "$db" \
    "UPDATE DownloadClients
        SET Settings = replace(Settings, '${OLD_IP}', 'localhost')
      WHERE Settings LIKE '%${OLD_IP}%';
     SELECT '  updated rows: ' || changes();"
  systemctl start "$app"
  systemctl is-active "$app"
done

echo "Lidarr is removed from Prowlarr by 09-prowlarr-remove-lidarr.sh."
