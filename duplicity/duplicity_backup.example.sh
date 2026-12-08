#!/bin/bash
export PATH=/home/joppe/.local/bin:/usr/local/bin:/usr/bin:/bin

exec 9>/run/lock/duplicity-backup.lock
if ! flock -n 9; then
	echo "$(date -Is) Previous backup still running, skipping"
	exit 0
fi

echo "$(date -Is) Starting backup"

export PASSPHRASE='INJECT_PASSPHRASE'
export GOOGLE_SERVICE_JSON_FILE=/home/joppe/server1/duplicity/rclone-435014-cc5a3af12bc1.json

echo 'INJECT_GOOGLE_SERVICE_JSON' > $GOOGLE_SERVICE_JSON_FILE
DRIVE_ID='INJECT_DRIVE_ID'

# duplicity backup --verbosity info --progress --allow-source-mismatch --exclude-filelist /home/joppe/server1/duplicity/ignore_googledrive /home/joppe/files "gdrive://duplicity@rclone-435014.iam.gserviceaccount.com/server1_backup/?driveID=$DRIVE_ID"


for attempt in $(seq 1 10); do
	ssh -o BatchMode=yes -o ConnectTimeout=10 offsite true && break
	if [ "$attempt" -eq 10 ]; then
		echo "$(date -Is) Offsite host unreachable after 10 attempts, giving up"
		exit 1
	fi
	echo "$(date -Is) Offsite host unreachable (attempt $attempt), retrying in 30s"
	sleep 30
done

if ssh -o BatchMode=yes offsite "mountpoint -q /home/joppe/offsite-files"; then
	duplicity backup --verbosity info --allow-source-mismatch --exclude-filelist /home/joppe/server1/duplicity/ignore_offsite /home/joppe/files 'rsync://offsite://home/joppe/offsite-files/duplicity'
	status=$?
	echo "$(date -Is) Backup finished with exit code $status"
	exit $status
else
	echo "$(date -Is) Remote disk not mounted"
	exit 1
fi


# duplicity restore --verbosity info --progress --allow-source-mismatch \
#   'rsync://offsite//home/joppe/offsite-files/duplicity' \
#   /home/joppe/server1/duplicity2