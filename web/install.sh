#!/usr/bin/env bash
# Run with sudo on a new Amazon Linux 2023 lab instance.
set -euo pipefail
cd -- "$(dirname -- "$0")"
test "$(id -u)" = 0 || { echo 'Use sudo bash web/install.sh' >&2; exit 1; }
test -s index.html && test -s nginx.conf && test "$(cat health)" = OK
dnf install -y nginx
# Validate before replacing the active configuration. Keep the package original.
nginx -t -c "$PWD/nginx.conf"
if [[ ! -e /etc/nginx/nginx.conf.pre-peer-lab ]]; then
    cp -p /etc/nginx/nginx.conf /etc/nginx/nginx.conf.pre-peer-lab
fi
install -m 0644 index.html health /usr/share/nginx/html/
install -m 0644 nginx.conf /etc/nginx/nginx.conf
if command -v restorecon >/dev/null; then
    restorecon /etc/nginx/nginx.conf /usr/share/nginx/html/{index.html,health}
fi
nginx -t
systemctl enable nginx
if systemctl is-active --quiet nginx; then
    systemctl reload nginx
else
    systemctl start nginx
fi
systemctl is-active nginx
curl --noproxy '*' -fsS http://127.0.0.1/health | grep -Fx OK
