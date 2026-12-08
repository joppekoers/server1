#!/bin/bash
# Installs the daily duplicity backup cron job for the current user.
# Safe to run repeatedly: other crontab entries are kept and the old crontab is backed up first.
#
# Usage: ./install.sh [--uninstall]
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$DIR/duplicity_backup.sh"
LOG="$DIR/duplicity-backup.log"
CRON_LINE="0 3 * * * $SCRIPT >> $LOG 2>&1"
export PATH="$HOME/.local/bin:$PATH"

if [ "$EUID" -eq 0 ]; then
	echo "Do not run as root: the backup needs this user's crontab and ssh keys for 'offsite'"
	exit 1
fi

for cmd in crontab flock ssh; do
	if ! command -v "$cmd" >/dev/null; then
		echo "Missing required command: $cmd"
		exit 1
	fi
done

current="$(crontab -l 2>/dev/null || true)"
without_backup="$(printf '%s\n' "$current" | grep -vF "$SCRIPT" || true)"

if [ "${1:-}" = "--uninstall" ]; then
	desired="$without_backup"
else
	if ! command -v duplicity >/dev/null; then
		echo "Installing duplicity with pip..."
		python3 -m pip install --user duplicity
	fi

	if [ ! -f "$SCRIPT" ]; then
		echo "$SCRIPT not found, run 'make inject' in the repo root first"
		exit 1
	fi
	chmod +x "$SCRIPT"

	if ! ssh -o BatchMode=yes -o ConnectTimeout=10 offsite true; then
		echo "Warning: cannot ssh to 'offsite' without a prompt, the backup will fail until that works"
	fi

	desired="$(printf '%s\n%s\n' "$without_backup" "$CRON_LINE" | sed '/^$/d')"
fi

if [ "$(printf '%s\n' "$current" | sed '/^$/d')" = "$desired" ]; then
	echo "Crontab already up to date"
	exit 0
fi

backup="$HOME/.crontab.backup.$(date +%Y%m%d%H%M%S).$$"
printf '%s\n' "$current" > "$backup"
echo "Old crontab backed up to $backup"

diff <(printf '%s\n' "$current" | sed '/^$/d') <(printf '%s\n' "$desired") || true

if [ -z "$desired" ]; then
	crontab -r
else
	printf '%s\n' "$desired" | crontab -
fi
echo "Crontab updated"
