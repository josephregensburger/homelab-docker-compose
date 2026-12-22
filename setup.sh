#!/bin/sh
set -eu
cd "$(dirname "$0")"
umask 077

template=.env.example
target=${template%.example}

if [ ! -e "$target" ]; then
    (
        set -C
        while IFS= read -r line || [ -n "$line" ]; do
            case "$line" in
                *=GENERATE_SECRET)
                    secret=$(openssl rand -hex 32)
                    line="${line%=*}=$secret"
                    ;;
            esac
            printf '%s\n' "$line"
        done < "$template" > "$target"
    )
    echo "Created $target"
fi

docker compose config --quiet
