#!/usr/bin/env bash
set -euo pipefail

TARGET_USER="${1:-cia-admin}"
PACK_DIR="$(cd "$(dirname "$0")" && pwd)"
TS="$(date +%F-%H%M%S)"

if [[ $EUID -ne 0 ]]; then
  echo "Run as root: sudo bash $0 [username]"
  exit 1
fi

if ! id "$TARGET_USER" >/dev/null 2>&1; then
  echo "User '$TARGET_USER' does not exist."
  exit 1
fi

install -d -m 0755 /etc/ssh/sshd_config.d
cp -a /etc/ssh/sshd_config "/etc/ssh/sshd_config.bak-${TS}"
cp -a /etc/ssh/sshd_config.d "/etc/ssh/sshd_config.d.bak-${TS}"

# Drop-ins (authoritative settings)
cp -f "$PACK_DIR/99-hardening.conf" /etc/ssh/sshd_config.d/99-hardening.conf
cp -f "$PACK_DIR/50-cloud-init.conf" /etc/ssh/sshd_config.d/50-cloud-init.conf
chmod 0644 /etc/ssh/sshd_config.d/99-hardening.conf /etc/ssh/sshd_config.d/50-cloud-init.conf

# Ensure TARGET_USER is reflected in hardening file
sed -i "s/^AllowUsers .*/AllowUsers ${TARGET_USER}/" /etc/ssh/sshd_config.d/99-hardening.conf

# Keep base file aligned in case drop-ins are removed later
sed -i 's/^PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config || true
sed -i 's/^PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config || true

# Validate and apply
sshd -t
systemctl restart ssh

echo "Applied successfully for user: ${TARGET_USER}"
echo "Backups: /etc/ssh/sshd_config.bak-${TS} and /etc/ssh/sshd_config.d.bak-${TS}"
sshd -T | egrep 'passwordauthentication|permitrootlogin|allowusers|maxauthtries|x11forwarding|pubkeyauthentication'
