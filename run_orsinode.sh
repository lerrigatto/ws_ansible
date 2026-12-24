#!/bin/bash

ANSIBLE_NOCOWS=1 ansible-playbook \
  -i inventories  \
  --limit orsinode \
  outnodes_env.yml \
  -v \
  --ask-become-pass "$@"
