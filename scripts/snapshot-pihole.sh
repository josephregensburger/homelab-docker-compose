#!/usr/bin/env bash

set -Eeuo pipefail
umask 077

PROJECT="/home/joe/docker"
CONTAINER="homelab-pihole-1"
VOLUME="homelab_dns_config"
BACKUP="/mnt/lab-backups/pihole"
STAMP=$(date -u +%Y%m%dT%H%M%SZ)
NAME="pihole-${STAMP}"

STOPPED=0
STAGE=""
PARTIAL=""

cleanup() {
    if [[ "$STOPPED" == "1" ]]; then
        echo "Attempting to restart Pi-hole..."
        docker start "$CONTAINER" >/dev/null || \
            echo "ERROR: Pi-hole restart failed!" >&2
    fi

    if [[ -n "$PARTIAL" ]]; then
        rm -rf -- "$PARTIAL"
    fi

    if [[ -n "$STAGE" ]]; then
        rm -rf -- "$STAGE"
    fi
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

cd "$PROJECT"

# Trigger the systemd automount.
if ! ls -d "$BACKUP/." >/dev/null; then
    echo "ERROR: Cannot access backup directory."
    exit 1
fi

# Verify the expected Synology NFS export.
if ! findmnt -rn -T "$BACKUP" -o SOURCE,FSTYPE |
    grep -Fxq '192.168.4.32:/volume1/lab-backups nfs4'; then
    echo "ERROR: NFS backup destination unavailable."
    exit 1
fi

if [[ ! -w "$BACKUP" ]]; then
    echo "ERROR: Backup destination is not writable."
    exit 1
fi

# Verify Pi-hole is running.
if [[ "$(docker inspect -f '{{.State.Running}}' "$CONTAINER")" != "true" ]]; then
    echo "ERROR: Pi-hole is not running."
    exit 1
fi

STAGE=$(mktemp -d)

echo "Capturing deployment metadata..."

cp docker-compose.yml "$STAGE/"
cp .env.example "$STAGE/env.example"

git rev-parse HEAD > "$STAGE/git-commit.txt"
git status --short > "$STAGE/git-status.txt"

docker volume inspect "$VOLUME" \
    > "$STAGE/volume-info.json"

docker image inspect \
    "$(docker inspect -f '{{.Image}}' "$CONTAINER")" \
    > "$STAGE/image-info.json"

docker exec "$CONTAINER" pihole version \
    > "$STAGE/pihole-version.txt"

VOLUME_PATH=$(docker volume inspect \
    -f '{{.Mountpoint}}' "$VOLUME")

# Obtain sudo authorization before interrupting DNS.
sudo -v

echo "Stopping Pi-hole for consistent backup..."
STOPPED=1
docker stop --time 30 "$CONTAINER" >/dev/null

echo "Archiving persistent volume..."
sudo tar --numeric-owner \
    -czf - -C "$VOLUME_PATH" . \
    > "$STAGE/dns_config.tar.gz"

echo "Restarting Pi-hole..."
docker start "$CONTAINER" >/dev/null
STOPPED=0

echo "Generating checksums..."
(
    cd "$STAGE"
    sha256sum -- * > SHA256SUMS
    sha256sum -c SHA256SUMS
)

echo "Transferring snapshot to Synology..."
PARTIAL=$(mktemp -d "$BACKUP/.${NAME}.XXXXXX")
chmod 700 "$PARTIAL"
cp -p "$STAGE/"* "$PARTIAL/"

echo "Verifying remote snapshot..."
(
    cd "$PARTIAL"
    sha256sum -c SHA256SUMS
)

mv -T "$PARTIAL" "$BACKUP/$NAME"
PARTIAL=""

echo "Snapshot completed:"
echo "$BACKUP/$NAME"

