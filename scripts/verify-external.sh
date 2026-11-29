#!/usr/bin/env bash
# Run on the evaluator's PC, outside the EC2 instance.
set -euo pipefail
if [[ $# != 1 || ! $1 =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
    echo 'Usage: bash scripts/verify-external.sh PUBLIC_IPV4' >&2
    exit 2
fi
tmp=$(mktemp -d)
trap 'rm -f -- "$tmp/headers" "$tmp/body" "$tmp/expected"; rmdir -- "$tmp"' EXIT
url="http://$1/health"
printf 'Time (KST): %s\nExternal GET %s\n\n' "$(TZ=KST-9 date '+%F %T %z')" "$url"
status=$(curl -4 --noproxy '*' --connect-timeout 5 --max-time 12 --silent --show-error \
    --dump-header "$tmp/headers" --output "$tmp/body" --write-out '%{http_code}' "$url")
cat "$tmp/headers" "$tmp/body"
printf '\n'
printf 'OK\n' > "$tmp/expected"
if [[ "$status" != 200 ]] || ! cmp -s "$tmp/body" "$tmp/expected"; then
    echo 'FAIL: expected HTTP 200 and body bytes OK followed by LF.' >&2
    exit 1
fi
echo 'PASS: HTTP 200 / body matches web/health'
