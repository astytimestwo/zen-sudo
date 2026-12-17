#!/bin/sh
# Install the rule-based zen-sudo gatekeeper. Run from this folder:
#   sudo sh install.sh [USER]     USER = the account the agents run as (default: the one running sudo)
# Safe to run again.
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
set -e
[ "$(id -u)" = 0 ] || { echo "run as root: sudo sh install.sh"; exit 1; }
D=$(cd "$(dirname "$0")" && pwd)
[ -f "$D/zen-sudo" ] || { echo "missing $D/zen-sudo"; exit 1; }
U=${1:-${SUDO_USER:-}}
case "$U" in ''|root|-*|*[!a-z0-9_-]*) echo "say which user the agents run as: sudo sh install.sh USER"; exit 1 ;; esac
id "$U" >/dev/null 2>&1 || { echo "no such user: $U"; exit 1; }
sh -n "$D/zen-sudo"

# 1. Baselines: what counts as "the base system". Written once and never overwritten, so
#    services and packages added later stay manageable through the gate.
install -d -o root -g root -m 755 /etc/zen-sudo
[ -s /etc/zen-sudo/baseline-units ] || systemctl list-unit-files --no-legend --no-pager | awk '{print $1}' | sort -u > /etc/zen-sudo/baseline-units
[ -s /etc/zen-sudo/baseline-packages ] || dpkg-query -W -f '${Package}\n' | sort -u > /etc/zen-sudo/baseline-packages
chown root:root /etc/zen-sudo/baseline-units /etc/zen-sudo/baseline-packages
chmod 644 /etc/zen-sudo/baseline-units /etc/zen-sudo/baseline-packages

# 2. The gatekeeper and its log
install -o root -g root -m 755 "$D/zen-sudo" /usr/local/sbin/zen-sudo
[ -e /var/log/zen-sudo.log ] || { : > /var/log/zen-sudo.log; chmod 644 /var/log/zen-sudo.log; }

# 3. sudo rule, installed only if it validates, and removed again on any doubt.
T=$(mktemp /run/zen-sudoers.XXXXXX)
printf '# /etc/sudoers.d/zen-sudo (root:root 0440)\n# "%s" may run the gatekeeper as root without a password. Nothing else is passwordless.\n%s ALL=(root) NOPASSWD: /usr/local/sbin/zen-sudo\n' "$U" "$U" > "$T"
if ! visudo -cf "$T" >/dev/null 2>&1; then
	rm -f "$T"
	echo "ERROR: the sudo rule failed validation. NOT installed."
	exit 2
fi
install -o root -g root -m 440 "$T" /etc/sudoers.d/zen-sudo
rm -f "$T"
if ! visudo -c >/dev/null 2>&1; then
	rm -f /etc/sudoers.d/zen-sudo
	echo "ERROR: sudo's full configuration failed validation with the new rule. Rule REMOVED again."
	exit 2
fi
echo "zen-sudo installed for $U: $(wc -l < /etc/zen-sudo/baseline-units) base units, $(wc -l < /etc/zen-sudo/baseline-packages) base packages."
