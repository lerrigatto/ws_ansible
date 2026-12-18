#!/bin/bash
# Usage: ./run_servers.sh ["extra ansible-playbook args"]
#   ./run_servers.sh "--check --diff"   # drift check, changes nothing

ANSIBLE_NOCOWS=1 ansible-playbook \
  -i inventories  \
  --limit servers \
  servers_env.yml \
  -v \
  --ask-become-pass $1
