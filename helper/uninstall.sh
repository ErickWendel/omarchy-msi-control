#!/bin/bash
# Removes the msi-ec-control helper and its sudo rule.
set -e
sudo rm -f /etc/sudoers.d/msi-ec-control /usr/local/bin/msi-ec-control
echo "Removed msi-ec-control and its sudo rule"
