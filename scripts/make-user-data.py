"""Build EC2 user data from the supplied web directory and an OpenSSH public key."""
from pathlib import Path
import argparse
import base64
import gzip
import io
import shlex
import tarfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('public_key', type=Path, help='OpenSSH public key (.pub)')
parser.add_argument('output', type=Path, help='new user-data script to write')
args = parser.parse_args()
if args.public_key.suffix != '.pub':
    parser.error('Use the public .pub file.')
parts = args.public_key.read_text(encoding='utf-8').split()
if len(parts) < 2 or parts[0] not in {'ssh-ed25519', 'ssh-rsa'}:
    parser.error('Expected an OpenSSH Ed25519 or RSA public key.')
base64.b64decode(parts[1], validate=True)
public_key = ' '.join(parts[:2])
web = Path(__file__).resolve().parents[1] / 'web'
archive = io.BytesIO()
with tarfile.open(fileobj=archive, mode="w") as tar:
    for name in ("index.html", "health", "nginx.conf", "install.sh"):
        payload = (web / name).read_bytes().replace(b"\r\n", b"\n")
        entry = tarfile.TarInfo(name)
        entry.size = len(payload)
        entry.mode = 0o644
        tar.addfile(entry, io.BytesIO(payload))
bundle = base64.b64encode(gzip.compress(archive.getvalue(), mtime=0)).decode("ascii")
data = f"""#!/bin/bash
set -euo pipefail
install -d -m 0700 -o ec2-user -g ec2-user /home/ec2-user/.ssh
touch /home/ec2-user/.ssh/authorized_keys
chown ec2-user:ec2-user /home/ec2-user/.ssh/authorized_keys
chmod 0600 /home/ec2-user/.ssh/authorized_keys
key={shlex.quote(public_key)}
grep -Fxq "$key" /home/ec2-user/.ssh/authorized_keys || printf '%s\\n' "$key" >> /home/ec2-user/.ssh/authorized_keys
restorecon -R /home/ec2-user/.ssh
install -d -m 0700 /opt/peer-web
base64 --decode <<'PEER_WEB_BUNDLE' | tar -xz -C /opt/peer-web
{bundle}
PEER_WEB_BUNDLE
bash /opt/peer-web/install.sh
curl -fsS -o /dev/null -w 'localhost root -> %{{http_code}}\\n' http://localhost/
"""
payload = data.encode('utf-8')
if len(payload) > 16384:
    parser.error('Generated script exceeds the EC2 user-data limit of 16 KiB.')
with args.output.open('xb') as output_file:
    output_file.write(payload)
print(f'Wrote {len(payload)} bytes to {args.output}')
