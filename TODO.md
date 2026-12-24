# TODO list
- add client wireguard conf
- add samba confs for servers
- handle secrets
  - ssh keys
  - google-ddns creds (servers)
  - wireguard confs and keys (servers)
- refactor roles to use defaults
- check if servers still runs
- improve bootstrap process


# CLEAN RUN TODO
- No real working bootstrap
- base: group docker doesn't exist
- Asking ssh key every time, should move to http and install ssh env first
- Missing contirb and non-free repos
- Run apt upgrade at least once
- update-alternatives: using /usr/bin/vim.basic to provide /usr/bin/editor
- remove nano


# RADXA E20C TAILSCALE OUTNODES
Two boards, same config. RS127-D1E0O2: 1 GB RAM, no eMMC, boots from microSD.
Do every step on the first one, then repeat on the second.

## Base system
- [x] Flash Armbian Debian 13 (`26.11.0-trunk.173`, trixie, edge, minimal) and verify the card
- [x] Boot from microSD, serial console working (macOS needs baud 3000000, not 1500000)
- [x] Create `elacava` with password and sudo, lock root, disable root autologin
- [x] Connect Ethernet, `enp1s0` works (1 Gbit/s, DHCP)
- [ ] Test the second port (`end0`)
- [x] Reserve the IP on the router (`orsinode`: 192.168.1.200)
- [x] Set time zone (`Europe/Rome`)
- [x] Set hostname (first board: `orsinode`)
- [ ] Set locale

## Update kernel
- [x] Switch Armbian apt source from nightly `beta.armbian.com` to stable `apt.armbian.com`
- [x] `apt update` and full upgrade
- [x] Kernel 7.3.9 -> 7.3.10 (`linux-image-edge-rockchip64`, `linux-dtb-edge-rockchip64`)
- [x] Reboot, check `uname -r`
- [x] Hold the kernel packages
- [ ] Decide how often to update the kernel

## Remove the SSH password
- [x] Install the 1Password `SSH SqualoGigi` public key for `elacava` (only key)
- [x] Test key login from a second session before changing sshd
- [x] `PasswordAuthentication no`, `KbdInteractiveAuthentication no`, `PermitRootLogin no`
- [x] Check that password login is refused (the password stays for sudo and serial)

## Install Tailscale
- [x] Add the Tailscale trixie repo and install
- [x] Enable IPv4 and IPv6 forwarding
- [x] UDP GRO tuning with `ethtool` (`tailscale-gro.service`)
- [x] `tailscale up --advertise-exit-node`, sign in, approve the exit node
- [x] Disable key expiry for the node
- [x] Test from a client: public IP and DNS ok, about 100 Mbit/s
- [ ] IPv6 through the outnode: no answer in the test, check if the home line has it

## Harden (role `outnode`)
- [x] SSH only from 192.168.1.0/24 and the tailnet (nftables)
- [x] Reboot test: SSH, firewall and outnode come back without help
- [x] Logs already in RAM (armbian-ramlog, 50 MB) with a 20 MB journal limit
- [x] Test SSH over the tailnet (from another network)
- [x] Firewall: default deny for everything else inbound
- [x] Automatic security updates for Debian and Tailscale (kernel excluded)
- [x] Reboot on kernel panic (tested with a real one, SSH back after 40s)
- [x] Hardware watchdog enabled (30s)
- [x] Test the watchdog with a frozen system: the board resets itself, files intact
- [x] Disable `wpa_supplicant`, `armbian-firstrun-gui`, LLMNR
- [x] Sysctl: no ICMP redirects, hide kernel pointers

## Survive power and connection loss (role `outnode`, `resilience.yml`)
A power cut emptied files of a package installed just before: armbian uses `data=writeback,commit=120`.
- [x] ext4 `data=ordered`, commit every 5s, read-only on errors
- [x] Repair the filesystem at boot without asking (`fsck.repair=yes panic=10`)
- [x] Hard reset while writing: 400 files of 400 intact, SSH back after 24s
- [x] Kernel panic while writing: 400 files of 400 intact (1 of 50 files overwritten in place was empty)
- [x] `tailscaled`, `ssh` and `systemd-networkd` always restart
- [x] `outnode-netcheck`: router unreachable for 10 min restarts the network, 60 min reboots;
      tailscale offline for 10 min restarts `tailscaled` (logic tested with a stub)
- [ ] Unplug the Ethernet cable, then the power, and check that the outnode comes back

## Second board (`palanode`)
Different network from `orsinode`, DHCP only: reach it over tailscale (100.101.180.65).
There is no local access after the setup, so tailscale is the only way in.
- [x] Tailscale role, `outnodes` group, `outnodes_env.yml` and `run_orsinode.sh`
- [x] `outnode` role: apt source, kernel hold, time zone, SSH key, sshd and firewall
- [x] Add `palanode` to `outnodes` with its own `run_palanode.sh`
- [x] Flash a fresh card and verify it (in the Mac: writing over USB with `rkdeveloptool` hung)
- [x] Create the user, lock root, set `data=ordered` and reboot before installing packages
- [x] Full upgrade, kernel 7.3.10, reboot
- [x] Run the playbook, second run `changed=0` (also over tailscale)
- [x] Log in to tailscale, approve the exit node, disable key expiry
- [x] Reboot test: state `running`, SSH over tailscale, firewall, watchdog, updates and outnode are back
- [x] Password and root login refused, SSH blocked from another network
- [x] Exit node from a client: traffic and DNS go through it, about 200 Mbit/s (same LAN)
- [ ] Exit node from a client in another network
- [ ] IPv6 through the outnode: no answer in the test
- [ ] Crash tests (kernel panic, frozen system, hard reset): done only on `orsinode`
- [ ] Unplug the Ethernet cable, then the power, and check that it comes back
- [ ] Test the second port (`end0`)
