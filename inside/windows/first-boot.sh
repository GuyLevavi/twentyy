#!/usr/bin/env bash
# Runs in the new distro as root: first-boot.sh USER [CA]. Safe to run again.
set -euo pipefail
user="$1" ca="${2:-}"
[[ "$user" =~ ^[a-z_][a-z0-9_-]*$ ]] || { echo "bad user name: $user" >&2; exit 1; }
if ! id "$user" >/dev/null 2>&1; then
    useradd -m -s /bin/bash -U "$user"
    for g in sudo adm dialout cdrom plugdev users; do
        ! getent group "$g" >/dev/null || usermod -aG "$g" "$user"
    done
    # No password to forget: a WSL user is whoever is logged in to Windows.
    printf '%s ALL=(ALL) NOPASSWD:ALL\n' "$user" > "/etc/sudoers.d/twentyy-$user"
    chmod 440 "/etc/sudoers.d/twentyy-$user"
fi
cat > /etc/wsl.conf <<W
[boot]
systemd=true
[user]
default=$user
[interop]
appendWindowsPath=true
W
if [ -n "$ca" ] && [ -r "$ca" ]; then
    # One certificate per file, or update-ca-certificates takes only the first.
    d=/usr/local/share/ca-certificates
    cp "$ca" "$d/twentyy.crt"
    awk -v d="$d" '/BEGIN CERT/ { n++ } n { print > (d "/twentyy-" n ".crt") }' "$ca"
    update-ca-certificates >/dev/null 2>&1 || echo "update-ca-certificates failed" >&2
fi
# The image's own first-login wizard would ask for a user again.
if [ -f /etc/wsl-distribution.conf ]; then
    sed -i 's/^\(command *=\)/# \1/' /etc/wsl-distribution.conf
fi
echo "first boot done: $user"
