#!/usr/bin/env bash
# Homepage: point the unit env and the dashboard links at the new address.
# Browser links (href) -> 10.0.0.100; server-side widget fetches (url) -> localhost.
source "$(dirname "$0")/lib.sh"
require_root

UNIT=/etc/systemd/system/homepage.service
SERVICES=/opt/homepage/config/services.yaml
ALLOWED="${NEW_IP},${NEW_IP}:80,bacilla,bacilla:80,100.78.230.108,bacilla.tail2af015.ts.net"

log "homepage unit"
backup "$UNIT"
sed -i \
  -e "s|^Environment=HOSTNAME=.*|Environment=HOSTNAME=${NEW_IP}|" \
  -e "s|^Environment=HOMEPAGE_ALLOWED_HOSTS=.*|Environment=HOMEPAGE_ALLOWED_HOSTS=${ALLOWED}|" \
  "$UNIT"
grep -E '^Environment=(HOSTNAME|HOMEPAGE_ALLOWED_HOSTS)=' "$UNIT"

log "homepage services.yaml"
backup "$SERVICES"
sed -i \
  -e "/href:/s|${OLD_IP//./\\.}|${NEW_IP}|g" \
  -e "/url:/s|${OLD_IP//./\\.}|localhost|g" \
  "$SERVICES"
if grep -q "${OLD_IP//./\\.}" "$SERVICES"; then
  echo "  WARNING: old IP still present:" >&2
  grep -n "${OLD_IP//./\\.}" "$SERVICES" >&2
fi

systemctl daemon-reload
systemctl restart homepage
systemctl is-active homepage
