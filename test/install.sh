#!/bin/sh
# Runs inside a clean Debian container: installs the packages for its architecture and starts both programs.
# Usage: install.sh <directory with packages>
set -eu

dir=$1
arch=$(dpkg --print-architecture)
dpkg -i "$dir"/snapraid_*_"$arch".deb "$dir"/snapraid-daemon_*_"$arch".deb

snapraid -V
snapraidd -V
test -f /usr/lib/systemd/system/snapraidd.service
test -f /usr/share/snapraidd/commander.zip

echo "install test passed"
