#!/bin/sh
set -eu
cd "$(dirname "$0")"
umask 077
for template in .env.example */.env.example; do
    target=${template%.example}
    if [ ! -e "$target" ]; then
        secret=$(openssl rand -hex 32)
        (set -C; sed "s/=GENERATE_SECRET$/=$secret/" "$template" > "$target")
        echo "Created $target"
    fi
done
docker compose --profile dns config --quiet
