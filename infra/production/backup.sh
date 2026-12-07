#!/usr/bin/env sh
# PostgreSQL backup with checksum, compression, retention, and restricted permissions.
# Usage:
#   ./backup.sh /absolute/path/onesecond-YYYYMMDD.dump
#   BACKUP_DIR=/var/backups/reflexrush RETENTION_DAYS=14 ./backup.sh
set -eu
cd "$(dirname "$0")"
umask 077

retention_days="${RETENTION_DAYS:-14}"
if [ "${1:-}" != "" ]; then
    out="$1"
    case "$out" in /*) ;; *) echo 'Use an absolute output path.' >&2; exit 2 ;; esac
else
    backup_dir="${BACKUP_DIR:-/var/backups/reflexrush}"
    mkdir -p "$backup_dir"
    chmod 700 "$backup_dir"
    stamp="$(date -u +%Y%m%dT%H%M%SZ)"
    out="$backup_dir/onesecond-$stamp.dump"
fi

if [ -e "$out" ] || [ -e "${out}.gz" ] || [ -e "${out}.gz.sha256" ]; then
    echo 'The backup destination already exists.' >&2
    exit 2
fi

temp="$(mktemp "${out}.XXXXXX")"
trap 'rm -f "$temp" "${temp}.gz" "${temp}.sha256"' EXIT

echo "Backing up onesecond database to $out.gz"
if ! docker compose exec -T postgres pg_dump -U onesecond -d onesecond --format=custom > "$temp"; then
    echo 'pg_dump failed' >&2
    exit 1
fi
gzip -c "$temp" > "${temp}.gz"
checksum="$(shasum -a 256 "${temp}.gz" | awk '{print $1}')"
printf '%s  %s\n' "$checksum" "$(basename "${out}.gz")" > "${temp}.sha256"
# Both files are on the destination filesystem. Hard links atomically refuse existing paths.
ln "${temp}.gz" "${out}.gz"
ln "${temp}.sha256" "${out}.gz.sha256"
echo "OK checksum=$checksum file=${out}.gz"

if [ "${BACKUP_DIR:-}" != "" ] || [ "${1:-}" = "" ]; then
    find "${BACKUP_DIR:-$(dirname "$out")}" -maxdepth 1 -type f -name 'onesecond-*.dump.gz' -mtime +"$retention_days" -delete 2>/dev/null || true
    find "${BACKUP_DIR:-$(dirname "$out")}" -maxdepth 1 -type f -name 'onesecond-*.dump.gz.sha256' -mtime +"$retention_days" -delete 2>/dev/null || true
fi
