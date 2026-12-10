#!/bin/bash
# Installs the msi-ec-control helper and a sudo rule that lets the current user
# run only that helper without a password. Run as your normal user.
set -e
SRC=$(dirname "$(readlink -f "$0")")
USER_NAME=${SUDO_USER:-$USER}
[[ $USER_NAME =~ ^[a-z_][a-z0-9_-]*$ ]] || { echo "unexpected user name: $USER_NAME" >&2; exit 1; }
sudo install -o root -g root -m 0755 "$SRC/msi-ec-control" /usr/local/bin/msi-ec-control
tmp=$(mktemp)
echo "$USER_NAME ALL=(root) NOPASSWD: /usr/local/bin/msi-ec-control" > "$tmp"
sudo visudo -cf "$tmp"
sudo install -o root -g root -m 0440 "$tmp" /etc/sudoers.d/msi-ec-control
rm -f "$tmp"
echo "Installed /usr/local/bin/msi-ec-control and /etc/sudoers.d/msi-ec-control for $USER_NAME"
