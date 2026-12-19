#!/bin/sh
# Decision checks for zen-sudo. Runs nothing as root: every case uses --check.
#   sh test-cases.sh                 test the copy in this folder against a throwaway baseline
#   sh test-cases.sh --installed     test /usr/local/sbin/zen-sudo against the real baseline, plus real runs
D=$(cd "$(dirname "$0")" && pwd)
G="$D/zen-sudo"; REAL=0
if [ "$1" = --installed ]; then G=/usr/local/sbin/zen-sudo; REAL=1; fi
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
if [ $REAL -eq 0 ]; then
	# Throwaway baseline: the real system minus one package and one unit, which then count as "added later".
	dpkg-query -W -f '${Package}\n' | sort -u > "$T/all-packages"
	systemctl list-unit-files --no-legend --no-pager | awk '{print $1}' | sort -u > "$T/all-units"
	LATER_PKG=
	for p in gnome-mahjongg gnome-mines gnome-sudoku aisleriot rhythmbox transmission-gtk shotwell simple-scan cheese baobab yelp eog; do
		grep -qxF "$p" "$T/all-packages" && { LATER_PKG=$p; break; }
	done
	LATER_UNIT=
	for u in cups.service cups-browsed.service bluetooth.service ModemManager.service avahi-daemon.service; do
		grep -qxF "$u" "$T/all-units" && { LATER_UNIT=$u; break; }
	done
	grep -vxF "${LATER_PKG:-none}" "$T/all-packages" > "$T/baseline-packages"
	grep -vxF "${LATER_UNIT:-none}" "$T/all-units" > "$T/baseline-units"
	printf '# test\ntor\ntor-*\nfalkon\ndocker*\n' > "$T/deny-packages"
	printf 'frostline*\n' > "$T/protected-units"
	export ZEN_SUDO_TEST_BASE="$T"
fi
pass=0; fail=0
t() {   # t ALLOWED|REFUSED <command...>
	want=$1; shift
	"$G" --check "$@" >/dev/null 2>&1; rc=$?
	case "$want:$rc" in ALLOWED:0|REFUSED:77|USAGE:64) pass=$((pass + 1)) ;; *) fail=$((fail + 1)); echo "FAIL (wanted $want, got exit $rc): $*" ;; esac
}
has() { for d in /usr/sbin /usr/bin /sbin /bin; do [ -x "$d/$1" ] && return 0; done; return 1; }

# --- usage
t USAGE
# --- never allowed
for c in sh bash dash python3 perl env su sudo pkexec systemd-run xargs find tee cp mv rm chmod chown mkdir ln dd tar vi nano less git curl wget reboot shutdown poweroff useradd usermod passwd visudo modprobe sysctl mount umount mkfs.ext4 cryptsetup dpkg snap add-apt-repository docker lxc ip nmcli tailscale crontab kill install; do t REFUSED $c; done
t REFUSED /usr/local/bin/claude
t REFUSED /home/someone/x
t REFUSED ./zen-sudo
t REFUSED "ba sh"
# --- packages
t ALLOWED apt-get update
t REFUSED apt-get update -o Foo=bar
t ALLOWED apt-get install ffmpeg
t ALLOWED apt install -y ffmpeg rclone
t ALLOWED apt-get install --no-install-recommends ffmpeg
t REFUSED apt-get install
t REFUSED apt-get install ./x.deb
t REFUSED apt-get install /tmp/x.deb
t REFUSED apt-get install ffmpeg=1.0
t REFUSED apt-get install ffmpeg/noble
t REFUSED apt-get install ffmpeg-
t REFUSED apt-get install 'ffmp.g'
t REFUSED apt-get install no-such-package-zzz
t REFUSED apt-get install -o DPkg::Pre-Invoke::=id ffmpeg
t REFUSED apt-get install -c /tmp/apt.conf ffmpeg
t REFUSED apt-get install --allow-unauthenticated ffmpeg
t REFUSED apt-get install -t experimental ffmpeg
t REFUSED apt-get install openssh-server
t REFUSED apt-get install ssh
t REFUSED apt-get install sudo
t REFUSED apt-get install xrdp
t REFUSED apt-get install task-ssh-server
t REFUSED apt-get install walinuxagent
t REFUSED apt-get install gitso
t REFUSED apt-get install opendoas
t REFUSED apt-get install linux-image-generic
t REFUSED apt-get install zfs-dkms
t REFUSED apt-get install libpam-ssh
t REFUSED apt-get install systemd-container
t REFUSED apt-get install libvirt-daemon-system
if [ $REAL -eq 0 ]; then
	t REFUSED apt-get install tor
	t REFUSED apt-get install falkon
	t REFUSED apt-get install docker.io
	t REFUSED apt-get install torbrowser-launcher
	t ALLOWED apt-get install torcs-data
	t REFUSED systemctl stop frostline.service
	t REFUSED systemctl disable frostline
	t REFUSED systemctl disable --now frostline-valve.timer
	t REFUSED systemctl restart frostline
	t ALLOWED systemctl status frostline
fi
t ALLOWED apt-get upgrade
t ALLOWED apt upgrade
t ALLOWED apt-get upgrade -y
t ALLOWED apt upgrade -y -q
t REFUSED apt-get upgrade ffmpeg
t REFUSED apt-get upgrade --with-new-pkgs
t REFUSED apt-get upgrade -o Dpkg::Options::=--force-confnew
t REFUSED apt-get upgrade -o APT::Get::Remove=true
t REFUSED apt-get upgrade -c /tmp/apt.conf
t REFUSED apt-get upgrade --allow-unauthenticated
t REFUSED apt-get upgrade -t experimental
t REFUSED apt-get upgrade --fix-broken
t REFUSED apt-get upgrade -s
t REFUSED apt upgrade --autoremove
t REFUSED apt-get dist-upgrade
t REFUSED apt-get full-upgrade
t REFUSED apt-get autoremove
t REFUSED apt-get source ffmpeg
t REFUSED apt-get download ffmpeg
t REFUSED apt-get remove bash
t REFUSED apt-get remove sudo
t REFUSED apt-get purge systemd
t REFUSED apt-get remove coreutils
t REFUSED apt-get remove no-such-package-zzz
t REFUSED apt-get remove git
t REFUSED apt-get remove
if [ $REAL -eq 0 ] && [ -n "$LATER_PKG" ]; then t ALLOWED apt-get remove "$LATER_PKG"; t ALLOWED apt-get purge -y "$LATER_PKG"; fi
# --- services
t ALLOWED systemctl status ssh
t ALLOWED systemctl status NetworkManager.service
t ALLOWED systemctl status -n50 cron
t ALLOWED systemctl is-active tailscaled
t ALLOWED systemctl is-enabled bluetooth.service
t REFUSED systemctl
t REFUSED systemctl status
t REFUSED systemctl restart NetworkManager
t REFUSED systemctl stop tailscaled
t REFUSED systemctl disable --now systemd-resolved
t REFUSED systemctl restart getty@tty1.service
t REFUSED systemctl start no-such-unit-zzz
t REFUSED systemctl start ../../tmp/x.service
t REFUSED systemctl start /tmp/x.service
t REFUSED systemctl start x.mount
t REFUSED systemctl start a b
t REFUSED systemctl start --user foo
t REFUSED systemctl -H host status ssh
t REFUSED systemctl --root=/tmp enable foo
t REFUSED systemctl status --now ssh
t REFUSED systemctl edit ssh
t REFUSED systemctl link /tmp/x.service
t REFUSED systemctl mask ssh
t REFUSED systemctl daemon-reload
t REFUSED systemctl set-property ssh CPUQuota=1%
t REFUSED systemctl isolate rescue.target
t REFUSED systemctl reboot
t REFUSED systemctl poweroff
t REFUSED systemctl cat ssh
t REFUSED systemctl show ssh
if [ $REAL -eq 0 ] && [ -n "$LATER_UNIT" ]; then
	t ALLOWED systemctl restart "$LATER_UNIT"
	t ALLOWED systemctl enable --now "$LATER_UNIT"
	t ALLOWED systemctl stop "${LATER_UNIT%.service}"
fi
# --- logs
t ALLOWED dmesg
t ALLOWED dmesg -T
t ALLOWED dmesg -T -l err,warn
t REFUSED dmesg -C
t REFUSED dmesg -c
t REFUSED dmesg -w
t REFUSED dmesg -H
t REFUSED dmesg -n 1
t REFUSED dmesg -F /etc/shadow
t REFUSED dmesg -l
t ALLOWED journalctl -b -n 100
t ALLOWED journalctl -u ssh --since yesterday
t ALLOWED journalctl -k -b -1
t ALLOWED journalctl -p err -b -o short-iso
t ALLOWED journalctl _SYSTEMD_UNIT=cron.service -n20
t ALLOWED journalctl --unit=cron.service -g error -r
t REFUSED journalctl -f
t REFUSED journalctl --follow
t REFUSED journalctl --file=/etc/shadow
t REFUSED journalctl --file /etc/shadow
t REFUSED journalctl -D /tmp
t REFUSED journalctl --directory=/tmp
t REFUSED journalctl --root=/tmp
t REFUSED journalctl --vacuum-size=1M
t REFUSED journalctl --vacuum-time=1s
t REFUSED journalctl --rotate
t REFUSED journalctl --flush
t REFUSED journalctl --setup-keys
t REFUSED journalctl --update-catalog
t REFUSED journalctl /usr/bin/bash
t REFUSED journalctl -u
t REFUSED journalctl -M host
t REFUSED journalctl --cursor-file=/etc/x
# --- reading
t ALLOWED cat /etc/fstab
t ALLOWED head -n 5 /var/log/syslog
t ALLOWED tail -n 20 /var/log/auth.log
t ALLOWED ls -la /var/log
t REFUSED stat /etc/sudoers.d/../fstab
t ALLOWED du -sh /var/lib/apt
t ALLOWED wc -l /etc/passwd
t ALLOWED grep -i error /var/log/syslog
t REFUSED cat /etc/shadow
t REFUSED cat /etc/shadow-
t REFUSED cat /etc/gshadow
t REFUSED cat /etc/sudoers
t REFUSED cat /etc/sudoers.d/zen-sudo
t REFUSED ls /etc/sudoers.d
t REFUSED cat /etc/ssh/ssh_host_ed25519_key
t REFUSED cat /root/.bashrc
t REFUSED ls /root
t REFUSED cat /etc/NetworkManager/system-connections/home.nmconnection
t REFUSED ls /etc/NetworkManager/system-connections
t REFUSED cat /var/lib/tailscale/tailscaled.state
t REFUSED cat /var/lib/bluetooth/x/y/info
t REFUSED cat /proc/1/environ
t REFUSED cat /proc/self/environ
t REFUSED cat /proc/kcore
t REFUSED cat /dev/nvme0n1
t REFUSED head -c 100 /dev/mem
t REFUSED cat /home/someone/.ssh/id_ed25519
t REFUSED cat /etc/../etc/shadow
t REFUSED cat /var/log/../../etc/shadow
t REFUSED wc --files0-from=/etc/shadow
t REFUSED du --files0-from=/etc/shadow
t REFUSED tail -f /var/log/syslog
t REFUSED tail -n5 -F /var/log/syslog
t REFUSED tail --follow=name /var/log/syslog
t REFUSED grep -r root /etc
t REFUSED grep -R root /etc
t REFUSED grep -f /etc/shadow /etc/passwd
t REFUSED grep --file=/etc/shadow x /etc/passwd
t REFUSED grep root /etc/shadow
t REFUSED grep -e root /etc/shadow
t REFUSED grep -ex /etc/shadow
t REFUSED grep -d recurse root /etc
ln -s /etc/shadow "$T/link"; t REFUSED cat "$T/link"
ln -s /root "$T/rootdir"; t REFUSED ls "$T/rootdir/"
t REFUSED cat "$T/rootdir/.bashrc"
# --- hardware and network, read-only
t ALLOWED blkid
t ALLOWED blkid /dev/nvme0n1p5
t REFUSED blkid -o export /etc/shadow
t REFUSED blkid '/dev/x;id'
t ALLOWED fdisk -l
t ALLOWED fdisk -l /dev/nvme0n1
t REFUSED fdisk /dev/nvme0n1
t REFUSED fdisk -l /etc/shadow
t REFUSED fdisk -l -w always /dev/nvme0n1
t ALLOWED dmidecode
t ALLOWED dmidecode -t memory
t ALLOWED dmidecode -s system-product-name
t REFUSED dmidecode --dump-bin /tmp/x
t REFUSED dmidecode -d /etc/shadow
t REFUSED dmidecode --from-dump /etc/shadow
t ALLOWED lsusb -v
t REFUSED lsusb -D /dev/sda
t ALLOWED lspci -vv
t ALLOWED lspci -nnk -s 00:1f.3
t REFUSED lspci -F /etc/shadow
t REFUSED lspci -O dump.name=/etc/shadow
t REFUSED lspci -xxx
t ALLOWED ss -tulpn
t REFUSED ss -K dst 1.2.3.4
t REFUSED ss --kill
t REFUSED ss -D /tmp/x
t REFUSED ss -F /etc/shadow
t ALLOWED iptables -S
t ALLOWED iptables -L -n -v
t ALLOWED ip6tables -t nat -L
t REFUSED iptables -F
t REFUSED iptables -A INPUT -j ACCEPT
t REFUSED iptables -P INPUT ACCEPT
t REFUSED iptables -L --modprobe=/tmp/x
t REFUSED iptables
t ALLOWED nft list ruleset
t REFUSED nft flush ruleset
t REFUSED nft -f /tmp/x
t REFUSED nft list ruleset -f /tmp/x
t ALLOWED ufw status
t ALLOWED ufw status verbose
t REFUSED ufw disable
t REFUSED ufw allow 22
t REFUSED ufw reset
if has sshd; then t ALLOWED sshd -T; fi
t REFUSED sshd
t REFUSED sshd -D
t REFUSED sshd -T -f /tmp/x
if has smartctl; then t ALLOWED smartctl -a /dev/nvme0n1; fi
t REFUSED smartctl -t long /dev/nvme0n1
t REFUSED smartctl -s off /dev/nvme0n1
t REFUSED smartctl -a /etc/shadow

echo "decision checks: $pass passed, $fail failed"
if [ $REAL -eq 1 ]; then
	echo "--- real runs through sudo (need the installed rule)"
	r() { sudo -n /usr/local/sbin/zen-sudo "$@" >/dev/null 2>&1; echo "exit $?: $*"; }
	r dmesg -l err
	r cat /etc/shadow
	r bash -c id
	r systemctl is-active cron
	sudo -n true 2>/dev/null && echo "WARNING: plain sudo works without a password" || echo "ok: plain sudo still asks for the password"
	tail -n 4 /var/log/zen-sudo.log | cut -c1-160
fi
[ $fail -eq 0 ]
