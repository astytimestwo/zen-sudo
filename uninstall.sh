#!/bin/sh
# Remove the zen-sudo gatekeeper. Run as root. The log and the baseline lists are kept.
PATH=/usr/sbin:/usr/bin:/sbin:/bin
[ "$(id -u)" = 0 ] || { echo "run as root: sudo sh uninstall.sh"; exit 1; }
rm -f /etc/sudoers.d/zen-sudo /usr/local/sbin/zen-sudo
echo "zen-sudo removed (kept: /etc/zen-sudo, /var/log/zen-sudo.log)."
