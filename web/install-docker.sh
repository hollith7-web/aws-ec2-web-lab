#!/usr/bin/env bash
# Run on Amazon Linux 2023 after copying this directory to EC2.
set -euo pipefail
cd -- "$(dirname -- "$0")"
test "$(id -u)" = 0 || { echo 'Use sudo bash web/install-docker.sh' >&2; exit 1; }
test -s index.html && test -s nginx.conf && test "$(cat health)" = OK

image=public.ecr.aws/nginx/nginx:alpine
dnf install -y docker
systemctl enable --now docker
docker pull "$image"
digest=$(docker image inspect --format '{{index .RepoDigests 0}}' "$image")

# Validate the same configuration before switching the public listener.
docker run --rm --mount "type=bind,src=$PWD/nginx.conf,dst=/etc/nginx/nginx.conf,readonly" "$digest" nginx -t
systemctl disable --now nginx
if docker container inspect peer-nginx >/dev/null 2>&1; then
    docker rm -f peer-nginx
fi
if ! docker run -d --name peer-nginx --restart unless-stopped --publish 80:80 \
    --mount "type=bind,src=$PWD/nginx.conf,dst=/etc/nginx/nginx.conf,readonly" \
    --mount "type=bind,src=$PWD/index.html,dst=/usr/share/nginx/html/index.html,readonly" \
    --mount "type=bind,src=$PWD/health,dst=/usr/share/nginx/html/health,readonly" \
    "$digest"; then
    systemctl enable --now nginx
    exit 1
fi

for attempt in {1..12}; do
    if curl --noproxy '*' -fsS http://127.0.0.1/health | grep -Fxq OK; then
        printf 'Image digest: %s\n' "$digest"
        docker ps --filter name=^/peer-nginx$ --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'
        exit 0
    fi
    sleep 1
done
docker logs --tail 20 peer-nginx >&2
docker rm -f peer-nginx
systemctl enable --now nginx
exit 1
