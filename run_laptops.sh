#!/bin/bash

ANSIBLE_NOCOWS=1 ansible-playbook \
  -i inventories/workstations \
  laptops_env.yml \
  -v \
  --ask-become-pass "$@"
