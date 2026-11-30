#!/usr/bin/env sh
set -eu
out="${1:?Specify a new absolute destination for the dump}"
case "$out" in /*) ;; *) echo 'Use an absolute output path.' >&2; exit 2 ;; esac
cd "$(dirname "$0")"
umask 077
if [ -e "$out" ]; then
    echo 'The backup destination already exists.' >&2
    exit 2
fi
temp="$(mktemp "${out}.XXXXXX")"
trap 'rm -f "$temp"' EXIT
docker compose exec -T postgres pg_dump -U onesecond -d onesecond --format=custom > "$temp"
mv -n "$temp" "$out"
