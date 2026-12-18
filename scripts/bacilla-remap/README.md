# bacilla remap fixes (192.168.1.100 -> 10.0.0.100)

Each script fixes one thing, backs up what it edits to /var/backups/bacilla-remap/,
and can be run on its own. Re-running is safe.

| Script | Needs root | What it does |
|---|---|---|
| 01-homepage.sh | yes | Unit env + services.yaml (links -> 10.0.0.100, widgets -> localhost), restart |
| 02-transmission.sh | yes | rpc-whitelist -> 127.0.0.1,::1,10.0.0.*,100.*.*.* (stops/starts daemon) |
| 03-arr-download-clients.sh | yes | Sonarr/Radarr/Prowlarr Transmission host -> localhost (stops/starts each) |
| 04-tracker-sync.sh | yes | /opt/scripts/transmission-tracker-sync.sh RPC_HOST -> localhost:9091 |
| 05-nfs-exports.sh | yes | /etc/exports ACL -> 10.0.0.0/24, exportfs -ra |
| 06-nftables.sh | yes | Replaces broken /etc/nftables.conf with the Debian default, restarts nftables + tailscaled |
| 07-eno2-dhcp.sh | yes | eno2 static 192.168.2.2 -> DHCP (no gateway, metric 200, ARP sysctls), left DOWN; enable with `sudo ifup eno2` |
| 08-k3s-disable.sh | yes | Stops, disables and masks k3s-node (unit file moved to the backup dir, binaries kept) |
| 09-prowlarr-remove-lidarr.sh | yes | Fixes *arr DB file ownership, then removes the Lidarr app from Prowlarr via its API |
| 10-ip-forwarding-off.sh | yes | Removes /etc/sysctl.d/99-tailscale.conf, sets ip_forward / ipv6 forwarding to 0 |
| 99-verify.sh | no (sudo for more) | Leftover old-IP refs, failed units, HTTP checks |
| run-all.sh | yes | All of the above in order |

    sudo ~/scripts/run-all.sh        # everything
    sudo ~/scripts/run-all.sh 04     # resume from step 04

Not covered: NFS clients
and app bookmarks elsewhere on the LAN, router port forwards / DHCP reservations.

Backups live in /var/backups/bacilla-remap/ (mode 0700: they include app DBs,
API keys and the k3s join token).

Do not open the *arr SQLite DBs as another user (even with -readonly): it can leave
-wal/-shm files the app cannot write. Use the API, or `sudo -u <app> sqlite3`.
