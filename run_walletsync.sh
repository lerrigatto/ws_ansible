#!/bin/bash
# Installs only walletsync on bacilla. Needs Go and access to the private walletsync repo.
#   ./run_walletsync.sh                  # install or update
#   ./run_walletsync.sh --check --diff   # drift check, changes nothing
#   WALLETSYNC_SECRETS_DIR=~/walletsync-secrets ./run_walletsync.sh   # also the secrets
# Away from the LAN, over tailscale, add:
#   -e ansible_host=100.78.230.108 -e "ansible_ssh_common_args='-o HostKeyAlias=10.0.0.100'"
set -euo pipefail
cd "$(dirname "$0")"

if [[ -n "${WALLETSYNC_SECRETS_DIR:-}" && ! -d "$WALLETSYNC_SECRETS_DIR" ]]; then
  echo "WALLETSYNC_SECRETS_DIR is not a folder: $WALLETSYNC_SECRETS_DIR" >&2
  exit 1
fi

ANSIBLE_NOCOWS=1 ansible-playbook \
  -i inventories \
  --limit servers \
  --tags walletsync \
  servers_env.yml \
  --ask-become-pass "$@"
