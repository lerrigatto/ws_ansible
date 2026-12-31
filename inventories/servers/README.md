# bacilla — server state

Snapshot taken **2026-12-18** over `ssh elacava@10.0.0.100` (non-root, no sudo, so
root-only files such as root's crontab and `/root/ddns.creds` were not inspected).

The LAN was renumbered from `192.168.1.0/24` to `10.0.0.0/24`. The host itself is
already on the new address; several services are still configured for the old one
(see [Address remap](#address-remap-19216811000--1000100)).

## Host

| | |
|---|---|
| Hostname | `bacilla` (`bacilla.lerrigatto.dev` in `/etc/hosts`) |
| OS | Debian 13 (trixie), kernel 6.12.94+deb13-amd64 |
| CPU / RAM | Intel Celeron G1610T (2 cores), 11 GiB RAM, 11 GiB swap |
| Root disk | `/dev/sdd1`, 106 G (16 G used) |
| ZFS pool | `backup`: raidz1 over `sda sdb sdc sde`, 10.9 T, **79 % full**, ONLINE, no errors. `zpool upgrade` available (not run). |
| SSH | port **22** (the old inventory said 4022; nothing listens there) |

## Network

| Interface | Address | Notes |
|---|---|---|
| `eno1` | `10.0.0.100/24`, gw `10.0.0.1` | Main LAN. Old `192.168.1.100/24` gw `192.168.1.254` left commented in `/etc/network/interfaces`. |
| `eno2` | `192.168.2.2/24` static (to be moved to DHCP, left down; enable with `ifup eno2`, e.g. from iLO) | Was the VPN tunnel link, now retired (VPN is on the router). Cabled to the main LAN: 10.0.0.x hosts show in its neighbour table. |
| `tailscale0` | `100.78.230.108` | Tailnet `tail2af015.ts.net`; Its DNS is off (`--accept-dns=false`): it refused public names on 2026-12-26. No advertised routes. |

## Active services

All run as native systemd units (no Docker on this host).

| Service | Unit | Port | Config / data | Notes |
|---|---|---|---|---|
| Homepage dashboard | `homepage` | 80 | `/opt/homepage` (`config/services.yaml`), unit env in `/etc/systemd/system/homepage.service` | Runs `pnpm start` (Next.js). **Old IP in unit + services.yaml.** |
| Jellyfin | `jellyfin` | 8096 (+ 7359/udp discovery) | `/etc/jellyfin`, `/var/lib/jellyfin` | |
| Navidrome | `navidrome` | 4533 | `/etc/navidrome/navidrome.toml`, `/var/lib/navidrome` | |
| Transmission | `transmission-daemon` | 9091 RPC, 12347 peer | `/etc/transmission-daemon/settings.json` | Drop-in runs `--log-level=debug`. **`rpc-whitelist` is `192.168.1.*`.** |
| Sonarr | `sonarr` | 8989 | `/opt/Sonarr`, `/var/lib/sonarr` | **Download client host = 192.168.1.100.** |
| Radarr | `radarr` | 7878 | `/opt/Radarr`, `/var/lib/radarr` | **Download client host = 192.168.1.100.** |
| Prowlarr | `prowlarr` | 9696 | `/opt/Prowlarr`, `/var/lib/prowlarr` | Apps: Radarr, Sonarr, Lidarr (`localhost:8686`, **Lidarr is not installed**). **Download client host = 192.168.1.100.** |
| FlareSolverr | `flaresolverr` | 8191 | `/opt/flaresolverr` | Used by Prowlarr as proxy via `localhost:8191`. |
| NFS server | `nfs-server` + helpers | 2049, 111 | `/etc/exports` | Exports `/backup/media`. **Only to `192.168.1.0/24`.** |
| Samba | `smbd`, `nmbd` | 139, 445 | `/etc/samba/smb.conf` | Only the stock `[homes]`/`[printers]` shares are defined. |
| Tailscale | `tailscaled` | 41641/udp | | |
| ZFS | `zfs-zed`, `zfs-*` | | | Pool `backup`. |
| Misc | `ssh`, `cron`, `ntpsec`, `avahi-daemon`, `atop`, `rsyslog`, `rpcbind` | 22, 123, 5353 | | |

Scheduled jobs:

- `elacava` crontab: `0 4 * * * /opt/scripts/transmission-tracker-sync.sh` (**`RPC_HOST="192.168.1.100:9091"`**).
- `/etc/cron.d`: `atop`, `e2scrub_all`, `ntpsec`, `popularity-contest`, `sendmail`, `zfsutils-linux`.
- Standard systemd timers (apt, logrotate, man-db, dpkg backup, atop rotate).

ZFS datasets under `/backup`: `media` (20 G), `elacava-bkp` (6.3 T), `annamaria`,
`extmount`, plus leftover FreeBSD `jails`/`iocage` datasets from the old FreeNAS setup.

## Problems found

| Unit / item | State | Cause |
|---|---|---|
| `nftables.service` | failed | First line of `/etc/nftables.conf` is `-e #!/usr/sbin/nft -f` (written with `echo -e` by a shell that does not support it). The file is an old ruleset dump with stale Tailscale chains and a duplicated masquerade for the retired eno2 tunnel. Fix: Debian default config, then restart `tailscaled`. |
| `networking.service`, `ifup@eno2.service` | failed | `eno2` declares a second default `gateway 192.168.2.1`; the route already exists via `eno1`, so ifup fails. Fix: configure `eno2` for DHCP without a gateway (metric 200, `arp_ignore=1`/`arp_announce=2` since both NICs share the subnet), not started at boot. |
| `k3s-node.service` | stuck in `activating` for 21 h (to be disabled) | Agent targets `https://192.168.2.1:6443`, which is unreachable, and is started with `--node-ip 192.168.2.1` (the *server's* address; this host is `192.168.2.2`). The join token is in plain text in the unit file. |
| Download pipeline | broken | Sonarr/Radarr/Prowlarr talk to Transmission at `192.168.1.100`, which no longer exists, and Transmission's RPC whitelist would reject `10.0.0.x` anyway. |
| NFS | LAN clients rejected | Export ACL is still `192.168.1.0/24`. |
| `google-ddns` role | likely dead | Uses the Google Domains dyndns API, which was shut down; `bacilla.lerrigatto.dev` is probably not being updated. |
| IP forwarding | on | `/etc/sysctl.d/99-tailscale.conf` enables IPv4/IPv6 forwarding; not needed (no subnet routes, no exit node, tunnel gone). To be removed. |
| `wireguard` role | not deployed | `servers_env.yml` lists it, but Tailscale is what runs on the host and the site VPN now lives on the router. |

## Address remap (192.168.1.100 → 10.0.0.100)

Everything that runs on bacilla itself should use `localhost`, so it survives the
next renumbering. Needs sudo on the host.

Scripts for every step below, plus the nftables fix, moving `eno2` to DHCP (left
down), turning off IP forwarding, disabling `k3s-node` and removing Lidarr from
Prowlarr, are in [`scripts/bacilla-remap/`](../../scripts/bacilla-remap/) (deployed
on the host as `~elacava/scripts/`; run `sudo ~/scripts/run-all.sh [FROM]`). Each one
backs up what it edits to `/var/backups/bacilla-remap/` (root-only).

1. **Homepage**: in `/etc/systemd/system/homepage.service` set
   `HOSTNAME=10.0.0.100` and
   `HOMEPAGE_ALLOWED_HOSTS=10.0.0.100,10.0.0.100:80,bacilla,bacilla:80` (add the
   Tailscale name/IP if you browse it from the tailnet).
   In `/opt/homepage/config/services.yaml` replace `192.168.1.100` with `10.0.0.100`
   for `href` (opened by the browser) and with `localhost` for widget `url`
   (fetched by the server). Then `systemctl daemon-reload && systemctl restart homepage`.
2. **Transmission**: stop the daemon first (it rewrites `settings.json` on exit), set
   `"rpc-whitelist": "127.0.0.1,::1,10.0.0.*,100.*.*.*"`, start it again.
3. **Sonarr / Radarr / Prowlarr**: Settings → Download Clients → Transmission → host
   `localhost` (port 9091). Remove the Lidarr app from Prowlarr or install Lidarr.
4. **Tracker sync script**: in `/opt/scripts/transmission-tracker-sync.sh` set
   `RPC_HOST="localhost:9091"`.
5. **NFS**: in `/etc/exports` change the ACL to `10.0.0.0/24`, then `exportfs -ra`.
   Remount on the clients using `10.0.0.100:/backup/media`.
6. **Clients and bookmarks**: anything outside the host pointing at `192.168.1.100`
   (Jellyfin/Navidrome apps, NFS fstab entries, router port forwards and DHCP
   reservations) needs the new address too.
7. **Repo**: `inventories/servers/hosts` now points at `10.0.0.100:22`.

Check with: `grep -rn '192\.168\.1\.' /etc /opt /var/lib/{sonarr,radarr,prowlarr}/*.db`.

## Ansible

`servers_env.yml` describes this host as it runs today (roles `server_base`,
`server_network`, `nftables`, `nfs_server`, `media_stack`, `k3s_decommission`;
variables in `inventories/host_vars/bacilla.yml`). Check for drift, changing nothing:

    ./run_servers.sh "--check --diff"

Last clean run: 2026-12-18, `ok=33 changed=0 failed=0` (3 skipped: the
Transmission stop/edit/start block, which only runs when the whitelist differs).

Two files hold secrets and are **not** templated from this public repo:
`/opt/homepage/config/services.yaml` (widget API keys) and
`/etc/transmission-daemon/settings.json` (RPC password). Only their address lines
are enforced, with diff output off. Download clients, Prowlarr apps and *arr DB file
ownership are asserted through the apps' APIs and `find`, read-only.

Not managed: app installs under `/opt` (Sonarr, Radarr, Prowlarr, FlareSolverr,
Homepage), vendor apt repos (jellyfin, nodesource, tailscale), `navidrome.service`
and the jellyfin drop-in, Samba (stock `smb.conf`), ZFS. Packer 1.7.1 is installed
but orphaned: its HashiCorp repo is commented out since the trixie upgrade.

## CI runner

Role `ci_runner`: one GitHub Actions runner for the private repo
`automationrise/miramuseo-template`, label `bacilla`. It runs as the user `ci-runner`,
with its own rootless Docker and DDEV. Install or update it with `./run_ci_runner.sh`.

- **Only private repos.** On a public one, any pull request could run code here.
- Everything it writes is on a ZFS volume (`backup/ci-runner`, 60 GiB, mounted on
  `/srv/ci-runner`): `/` is a USB flash drive.
- Jobs have no sudo. Containers run as unprivileged users, and the system-wide Docker is
  masked: it would add firewall rules and hand out root.
- `/etc/ci-runner.nft` blocks jobs from this host's services, the LAN and the tailnet.
  This host's data folders are hidden from them (`ci_runner_hidden_paths`).
- Jobs share this host's kernel, and the runner's home persists between them. Containers,
  volumes and the checkout are removed before and after each job. Do not send jobs with
  production secrets here.
- Jobs cannot install packages. Add what they need to `roles/ci_runner/tasks/packages.yml`.
- PHP comes from `packages.sury.org`, pinned so that nothing else does, except `php-common` and
  `libpcre2`. Its version is `ci_runner_php_version`. Composer is the official build.
- Logs: `sudo journalctl _UID=$(id -u ci-runner)`. Shell:
  `sudo machinectl shell ci-runner@` (needs `systemd-container`).
- Remove: `sudo loginctl disable-linger ci-runner`, stop `user@<uid>`, unmount
  `/srv/ci-runner`, `sudo zfs destroy backup/ci-runner`, delete the user, delete the runner in the
  repo settings, and drop the role from `servers_env.yml`.

## OpenChamber

Role `openchamber`: a web server that runs coding agents (OpenCode and Claude Code). The
models run at cloud providers. Install it with `./run_openchamber.sh`.

- Address: `https://bacilla.tail2af015.ts.net:8443`, only in the tailnet. The server itself
  listens on localhost. Tailscale needs HTTPS certificates: turn them on one time at
  <https://login.tailscale.com/admin/dns>. Without them the role installs everything, but
  does not publish it.
- Password: made on the server. Read it with `sudo cat /etc/openchamber/ui-password`.
- Everything it writes is on a ZFS volume (`backup/openchamber`, 60 GiB, mounted on
  `/srv/openchamber`).
- **Updates**: nothing is pinned. Every night at 04:30, `openchamber-update.timer` installs the
  latest Claude Code, OpenChamber and Node 24. A new version must start on this CPU, which has
  no AVX, before it replaces the old one. For OpenChamber, its OpenCode must also be ready. A new OpenChamber or Node restarts the service, and
  that stops running sessions. Claude Code also updates itself. Do not use the update button of
  OpenChamber: the timer does not see that version. Update now:
  `sudo systemctl start openchamber-update`. Result: `journalctl -u openchamber-update`.
- Go back to the version before: point `/srv/openchamber/app/current` to the other folder in
  `/srv/openchamber/app` and restart `openchamber`. The next night updates it again.
- Agents run as the user `openchamber`, without sudo, SSH logins, cron jobs or user services.
  The unit hides this host's data folders (`openchamber_hidden_paths`). `/etc/openchamber.nft`
  blocks the LAN, the tailnet and this host's own services
  (`openchamber_denied_local_ports`: add the port of any new service).
- Logs: `sudo journalctl -u openchamber`.
- Remove: `sudo tailscale serve --https=8443 off`, `sudo systemctl disable --now
  openchamber openchamber-update.timer openchamber-firewall`, unmount `/srv/openchamber` and remove it from `/etc/fstab`,
  `sudo zfs destroy backup/openchamber`, delete the user, `/etc/openchamber`,
  `/etc/openchamber.nft`, `/etc/ssh/sshd_config.d/openchamber.conf` and the units, and drop the
  role from `servers_env.yml`. This deletes the sessions and all work that is not pushed.

### First sign-in

1. Open the address and sign in with the password.
2. In the terminal of OpenChamber, run `claude auth login`. Then connect Claude Agent in
   Settings, Providers.
3. Add the Ollama Cloud key in Settings, Providers.
4. Connect GitHub in Settings, Integrations, then clone the first repository.
5. Pair the Mac and the phone in Settings, Machines.

## walletsync

Role `walletsync`: a nightly job from the private repo `lerrigatto/walletsync`, with a
weekly encrypted backup. It is not part of `./run_servers.sh`. The computer that runs
Ansible needs Go and an SSH key that can read the private repo. The role builds
`master` from GitHub, so push a change before you deploy it.

    ./run_walletsync.sh                  # install or update
    ./run_walletsync.sh --check --diff   # drift check, changes nothing

### Secrets

Secrets are not in this repo. You collect them by hand, one time, in a private folder on
the computer that runs Ansible, outside every repo. Then the script copies them to the
server. Do not copy anything to bacilla by hand.

| File | Needed by | Where to get it |
|---|---|---|
| `wallet-token` | `walletsync.timer` | Wallet web app, Settings: generate an API token |
| `google-key.json` | `walletsync.timer` | Google Cloud: enable the Sheets API, create a service account, then a JSON key for it. Share the Sheet with its e-mail address as Editor |
| `backup-recipients` | `walletsync-backup.timer` | **public** age key (`age1...`) of a key pair made on your computer |
| `rclone.conf` | `walletsync-backup.timer` | section `[gdrive]` of an rclone configuration made on your computer |
| `fix-transfers.toml` | nothing, optional | rules for the manual command `fix-transfers` |

For the two backup files, `deploy/README.md` in the walletsync repo has the commands
(section 4, "Prepare the keys" and "Prepare rclone"). On a Mac:

    mkdir -m 700 ~/walletsync-secrets
    pbpaste > ~/walletsync-secrets/wallet-token    # after you copy the token
    mv ~/Downloads/KEY.json ~/walletsync-secrets/google-key.json
    grep -o 'age1[a-z0-9]*' walletsync-backup.key > ~/walletsync-secrets/backup-recipients
    WALLETSYNC_SECRETS_DIR=~/walletsync-secrets ./run_walletsync.sh

Keep the originals (token, JSON key, private age key, `rclone.conf`) in a password manager.
To replace one secret, do the same with only that file in the folder.

They go to `/etc/walletsync` (root only), and the output does not show them. Delete the
folder after the run. Later runs without the folder keep the secrets on the server.

### First installation

1. Run the script with the secrets folder. No timer starts.
2. Do section 3, "First run", of `deploy/README.md` in the walletsync repo, but not its
   `systemctl enable` command.
3. Add `walletsync.timer` to `walletsync_timers` in `inventories/host_vars/bacilla.yml` and
   run the script again.
4. Do the same for the backup: `sudo systemctl start walletsync-backup.service`, then add
   `walletsync-backup.timer`.

A timer that is not in `walletsync_timers` is stopped at the next run.
