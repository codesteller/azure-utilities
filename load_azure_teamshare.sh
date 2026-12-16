#!/usr/bin/env bash
# Mount the Azure Files share "team-share" at /mnt/team-share.
# Run as your normal user (not with sudo); the script calls sudo where needed.
# Safe to run more than once.
set -euo pipefail

ACCOUNT="gahandatasets"
SHARE="team-share"
MNT="/mnt/team-share"
CRED="/etc/smbcredentials/${ACCOUNT}.cred"
REMOTE="//${ACCOUNT}.file.core.windows.net/${SHARE}"

# Files on the share are owned by the invoking user (works even if run via sudo).
OWNER_UID="${SUDO_UID:-$(id -u)}"
OWNER_GID="${SUDO_GID:-$(id -g)}"
OPTS="vers=3.1.1,credentials=${CRED},uid=${OWNER_UID},gid=${OWNER_GID},dir_mode=0775,file_mode=0664,serverino,nosharesock,mfsymlinks,actimeo=30"

# 1. CIFS client
if ! command -v mount.cifs >/dev/null 2>&1; then
    echo "Installing cifs-utils..."
    sudo apt-get update
    sudo apt-get install -y cifs-utils
fi

# 2. Mount point and credentials directory
sudo mkdir -p "$MNT" /etc/smbcredentials

# 3. Credentials file (key is prompted for, never stored in this script)
if ! sudo test -f "$CRED"; then
    read -rsp "Storage account key for ${ACCOUNT}: " KEY; echo
    if [ -z "$KEY" ]; then
        echo "No key entered, aborting." >&2
        exit 1
    fi
    sudo install -m 600 /dev/null "$CRED"
    printf 'username=%s\npassword=%s\n' "$ACCOUNT" "$KEY" | sudo tee "$CRED" >/dev/null
    unset KEY
fi
sudo chmod 600 "$CRED"

# 4. fstab entry (added only if no entry for this mount point exists)
if grep -Eqs "^[^#]*[[:space:]]${MNT}[[:space:]]" /etc/fstab; then
    echo "fstab already has an entry for ${MNT}; leaving it unchanged."
else
    sudo cp /etc/fstab "/etc/fstab.bak.$(date +%Y%m%d%H%M%S)"
    echo "${REMOTE} ${MNT} cifs nofail,_netdev,x-systemd.automount,${OPTS} 0 0" | sudo tee -a /etc/fstab >/dev/null
    sudo systemctl daemon-reload
    echo "Added fstab entry for ${MNT}."
fi

# 5. Mount now
if mountpoint -q "$MNT"; then
    echo "${MNT} is already mounted."
else
    sudo mount "$MNT"
    echo "Mounted ${REMOTE} at ${MNT}."
fi
