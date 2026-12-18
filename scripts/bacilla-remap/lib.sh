# Shared helpers for the bacilla remap scripts. Sourced, not executed.
set -euo pipefail

readonly OLD_IP="192.168.1.100"
readonly NEW_IP="10.0.0.100"
readonly BACKUP_DIR="/var/backups/bacilla-remap"

require_root() {
  if [[ $EUID -ne 0 ]]; then
    echo "Run as root: sudo $0" >&2
    exit 1
  fi
}

# Copy a file to $BACKUP_DIR with a timestamp suffix before touching it.
backup() {
  local src=$1
  install -d -m 0700 "$BACKUP_DIR"
  chmod 0700 "$BACKUP_DIR"
  local dest="$BACKUP_DIR/$(basename "$src").$(date +%Y%m%d-%H%M%S)"
  cp -a "$src" "$dest"
  echo "  backup: $dest"
}

log() { echo "==> $*"; }

# *arr apps: make sure every file in the data dir is owned by the app user.
# A non-owner opening the SQLite DB (even read-only) can leave root/elacava-owned
# -wal/-shm files behind, after which the app gets "attempt to write a readonly database".
fix_arr_owner() {
  local app=$1 dir="/var/lib/$1"
  if [[ -z $(find "$dir" -maxdepth 1 ! -user "$app" -print -quit) ]]; then
    echo "  $app: ownership ok"
    return
  fi
  echo "  $app: fixing ownership of:"
  find "$dir" -maxdepth 1 ! -user "$app" -printf '    %u:%g %p\n'
  systemctl stop "$app"
  chown "$app:media" "$dir"/*.db*
  find "$dir" -maxdepth 1 ! -user "$app" -exec chown "$app:media" {} +
  systemctl start "$app"
}

# Wait until an *arr API answers 200 (after a restart).
wait_for_api() {
  local url=$1 key=$2
  for _ in $(seq 1 60); do
    [[ $(curl -s -o /dev/null -w '%{http_code}' -H "X-Api-Key: $key" "$url") == 200 ]] && return 0
    sleep 1
  done
  echo "  API at $url did not come up" >&2
  return 1
}
