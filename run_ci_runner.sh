#!/bin/bash
# Installs only the CI runner VM on bacilla. Needs gh, logged in as an admin of the repo.
#   ./run_ci_runner.sh                                 # install or update
#   ./run_ci_runner.sh -e ci_runner_rebuild=true       # new VM from scratch
# Away from the LAN, over tailscale, add:
#   -e ansible_host=100.78.230.108 -e "ansible_ssh_common_args='-o HostKeyAlias=10.0.0.100'"
set -euo pipefail
cd "$(dirname "$0")"

repo=$(awk '/^ci_runner_repo:/ {print $2}' roles/ci_runner/defaults/main.yml)
CI_RUNNER_TOKEN=$(gh api -X POST "repos/$repo/actions/runners/registration-token" --jq .token)
export CI_RUNNER_TOKEN

ANSIBLE_NOCOWS=1 ansible-playbook \
  -i inventories \
  --limit servers \
  --tags ci-runner \
  servers_env.yml \
  --ask-become-pass "$@"
