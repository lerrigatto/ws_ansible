#!/bin/bash
# Installs only OpenChamber on bacilla.
#   ./run_openchamber.sh                  # install, or change the settings
#   ./run_openchamber.sh --check --diff   # drift check, changes nothing
# Away from the LAN, over tailscale, add:
#   -e ansible_host=100.78.230.108 -e "ansible_ssh_common_args='-o HostKeyAlias=10.0.0.100'"
set -euo pipefail
cd "$(dirname "$0")"

ANSIBLE_NOCOWS=1 ansible-playbook \
  -i inventories \
  --limit servers \
  --tags openchamber \
  servers_env.yml \
  --ask-become-pass "$@"
