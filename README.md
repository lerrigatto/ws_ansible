# Workstation ansible

## Prerequisites
### Keys
- You need to add an ssh key in your user home folder.
- The ssh key you provide must be able to connect to github.com
- You need to copy the public key in the machines with:
  ``` ssh-copy-id -i local-pub-key-path ip-address-of-host ```
- Workstations need to have the ssh key in the authorized_hosts

## Bootstrap
If you have a clean debian 11 install you need to do the following in order to run all this.

- apt update && apt install git
- git clone https://github.com/lerrigatto/ws_ansible.git
- /sbin/usermod elacava -G sudo
- apt install $(cat bootstrap)
- run install.sh
- ./run_desktop.sh "--connection=local -t bitwarden"
- run get-install-key
- run run_desktop.sh "--connection=local"

Known issues of this process
- good luck getting the bitwarden CLI
- even more luck getting the keys from bwcli
- .local/bin not in path (install.sh)
- ansible req python 3.8 (got 3.7)
- must log ansible to file

BUT HEY! It kinda works...

## Servers
- `bacilla` (10.0.0.100): current state, services and pending fixes are in
  [inventories/servers/README.md](inventories/servers/README.md).

## Laptops
`laptops_env.yml` keeps `flipmostro` updated, awake (no suspend or hibernate, also
with the lid closed) and on tailscale. SSH accepts passwords only from
`192.168.1.0/24`, keys from anywhere. It does not run the desktop roles.

- once, install the 1Password `SSH SqualoGigi` key (plain `ssh-copy-id` picks another one).
  With `SSH_AUTH_SOCK` set to the 1Password agent:
  ```
  ssh-add -L | grep SqualoGigi > /tmp/squalogigi.pub
  ssh-copy-id -f -i /tmp/squalogigi.pub elacava@flipmostro.local
  ```
  Do this from the LAN. After that, Ansible connects over tailscale.
  `elacava` must exist first, with a password and in the `sudo` group. It is hidden from the
  gdm user list by `SystemAccount=true` in `/var/lib/AccountsService/users/elacava`.
- `./run_laptops.sh`
- on the first run, open the tailscale login link it prints
- the `ricoh_sp201n` role builds the driver for the Ricoh SP 201N network printer. Only that
  part: `./run_laptops.sh --tags printer`. On a Mac: `brew install jbigkit`, then in
  `roles/ricoh_sp201n/files` run `make` and `sudo make install`.

## Lint
CI (`.github/workflows/lint.yml`) runs a syntax check and `ansible-lint` on every pull
request. To run it locally, in a virtualenv:

    pip install -r requirements-lint.txt
    ansible-galaxy collection install -r requirements.yml
    ansible-lint --offline

Older findings are listed in `.ansible-lint-ignore`. When you fix one, delete its line.

## Attributions
Where necessary, you will find an ATTRIBUTION file detailing the source and licences of other people code.
