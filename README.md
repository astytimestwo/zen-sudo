# zen-sudo: let AI coding agents use sudo on Ubuntu, within fixed rules

AI coding agents (Claude Code, Codex and the like) run as your normal user and don't know your password. Now and then they need root for something harmless: installing a package from Ubuntu's own sources, restarting a service they set up, reading a system log. zen-sudo lets them do exactly those things by themselves, and nothing else.

```sh
sudo /usr/local/sbin/zen-sudo apt-get install jq       # allowed: runs
sudo /usr/local/sbin/zen-sudo systemctl restart ssh    # refused: base system, ask the owner
```

There is no AI in the gate, only fixed rules in one shell script. Anything not on the allowed list is refused, and the agent is told to ask you. It guards against mistakes by a cooperative agent. It is not a sandbox and won't stop a determined attacker: see [Limits](#limits).

Written for and tested on Ubuntu 26.10. It uses `apt`, `dpkg` and `systemd`, so it should work on other Debian-family systems, but only Ubuntu has been tried.

## How it works

1. The agent runs `sudo /usr/local/sbin/zen-sudo <command> [args...]`.
2. A sudo rule (`/etc/sudoers.d/zen-sudo`) lets the chosen user run exactly that program as root without a password. Nothing else is passwordless.
3. The gate checks the command and its arguments against its rules.
4. Allowed: it runs that one command directly as root (no shell, so pipes and redirects stay outside, as the normal user). Refused: it prints why and exits 77.
5. Every request is logged in `/var/log/zen-sudo.log`.

`zen-sudo --list` prints the rules. `zen-sudo --check <command>` says what would happen without running anything (no sudo needed).

Tell your agent about it, for example in your `CLAUDE.md` or `AGENTS.md`: "For root, use `sudo /usr/local/sbin/zen-sudo <command>`. If it refuses (exit 77), don't look for another way: tell me the exact command to run."

## What is allowed

- **Packages:** `apt-get update`. `apt-get upgrade [-y]`: newer versions of packages already installed, from the configured sources. The gate does a dry run first and refuses if the upgrade would remove anything or install a new package, so new kernels are kept back for the owner; existing config files are kept. `apt-get install <names>` for exact package names from the configured repositories. Before installing, the gate does a dry run and refuses if the package, or anything it would newly pull in, is about access or the system base (sudo, SSH server, remote desktop, firewall, kernel and kernel modules, boot, PAM, systemd, libvirt, ...), or if anything would be removed. `apt-get remove|purge` only for packages installed after the gate was set up, and only if nothing from the base system goes with them.
- **Services:** `systemctl status|is-active|is-enabled|is-failed` for any unit. `start|stop|restart|reload|try-restart|enable|disable` only for services, timers and sockets added after the gate was set up, and only units installed in the system folders.
- **Looking (read-only):** `dmesg`, `journalctl` (no follow, no files), `cat head tail wc ls stat du grep`, `blkid`, `fdisk -l`, `smartctl -a`, `dmidecode`, `lsusb -v`, `lspci -vv`, `ss`, `iptables -S/-L`, `nft list ruleset`, `ufw status`, `sshd -T`. Secrets and raw devices can't be read (`/etc/shadow`, sudo rules, SSH host keys, `/root`, Wi-Fi passwords, Tailscale state, Bluetooth and fingerprint data, other processes' memory and environment, users' SSH keys and agent credentials, ...).

## What is always refused

Shells and interpreters, editors, `reboot`/`shutdown`, accounts, groups and passwords, sudo rules, SSH and Tailscale setup, firewall and network changes, disks, mounts and boot, kernel modules and `sysctl`, root's cron, writing or deleting any file as root, new software sources (PPAs, `.deb` files, `dpkg -i`, `snap install`), `full-upgrade`, `dist-upgrade` and `autoremove`, `docker`/`lxc` as root, and downloading as root.

"Base system" means the units and packages that existed when the gate was installed (`/etc/zen-sudo/baseline-*`). Those files are written once and not overwritten on reinstall.

## Extra lists for blockers

Two optional files tighten it further. [Frostline](https://github.com/astytimestwo/frostline), a site and app blocker, installs them so the gate can't be used to get around it:

- `/etc/zen-sudo/deny-packages`: package name patterns that may never be installed (other browsers, VPNs, proxies, containers, ...).
- `/etc/zen-sudo/protected-units`: unit name patterns that may only be looked at, never stopped or disabled.

## Files

| Path | Owner, mode | What |
|---|---|---|
| `/usr/local/sbin/zen-sudo` | root 755 | the gate (all rules are in this one script) |
| `/etc/sudoers.d/zen-sudo` | root 440 | the one passwordless rule |
| `/etc/zen-sudo/baseline-units`, `baseline-packages` | root 644 | the base system lists |
| `/var/log/zen-sudo.log` | root 644 | requests, refusals, exit codes |

## Install, change, remove

```sh
git clone https://github.com/astytimestwo/zen-sudo && cd zen-sudo
sh test-cases.sh                 # no root; tests this copy against a throwaway baseline, must print 0 failed
sudo sh install.sh               # for the user running sudo; or: sudo sh install.sh AGENTUSER
sh test-cases.sh --installed     # as that user: must print 0 failed
sudo sh uninstall.sh             # removes the rule and the gate (keeps the log and baselines)
```

To change the rules, edit `zen-sudo`, run `sh test-cases.sh`, then `sudo sh install.sh` again.

## Questions

**Can't I just give Claude Code my sudo password?** You can, and then it can do anything. zen-sudo never needs the password and only runs what is on its list.

**Why not NOPASSWD for a few commands in sudoers?** That works for exact commands. It gets hard once arguments matter: `apt-get install` with any package name can bring in a new SSH server or remove other packages. zen-sudo does a dry run first and refuses if the install would touch the base system or remove anything.

**Does it work with agents other than Claude Code?** Yes. It is an ordinary command, so any agent that can run a shell command can use it.

**Does it work on Debian?** It should, since it uses `apt`, `dpkg` and `systemd`, but only Ubuntu 26.10 has been tested. For Alpine Linux and postmarketOS there is a sister script in [s10-linux-server](https://github.com/astytimestwo/s10-linux-server/tree/main/gatekeeper).

## Limits

- It guards against mistakes by a cooperative agent. It is not proof against someone deliberately racing it (for example swapping a file for a symlink between the check and the command).
- Packages from the configured repositories are trusted, including any third-party ones you added. An installed package can bring its own services, programs and setuid helpers. The list of refused package names can't be complete.
- Docker: `apt-get install docker.io` is allowed, but using Docker needs root or the `docker` group, and either one is full root access. Adding the user to that group bypasses this gate. The same goes for the `lxd` group if LXD is ever installed.
- Agents run as your user, so everything in your home folder (projects, keys, browser profiles) is already open to them without any gate. This only governs root.
- One plain command per call, nothing interactive (input is closed, pagers are off).

## License

MIT
