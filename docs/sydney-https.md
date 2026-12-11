# 시드니 시연 EC2에 HTTPS 적용하기

2026년 11월 29일, 시드니(`ap-southeast-2`)의 하루 시연 EC2에 무료 `sslip.io` 서브도메인과 Let’s Encrypt 인증서를 적용했다. Amazon Linux 2023의 Nginx가 같은 홈페이지와 `/health`를 HTTP 80번과 HTTPS 443번에서 제공하도록 구성했다. 아래 명령은 새 시연 EC2에서 이 구성을 재현하는 순서다. 과거 접속 주소와 응답은 저장된 로그에서 확인한다. [최초 HTTPS 검증 로그](evidence/sydney-demo-https.txt)

```text
외부 PC → DNS로 서브도메인의 IPv4 조회 → EC2 퍼블릭 IPv4
        → 보안 그룹 TCP 443 → Nginx에서 TLS 연결 → 홈페이지 또는 /health
```

## 1. 기존 HTTP 서비스와 보안 그룹 확인

EC2에서 [시드니 배포 절차](sydney-run.md#4-ssh-nginx-외부-응답과-docker)에 따라 호스트 Nginx와 웹 파일을 설치한다. 이 저장소의 Nginx 설정은 `/usr/share/nginx/html`을 웹 루트로 사용한다. SSH로 연결된 EC2에서 `curl -i http://localhost/health`를 실행하면 `200 OK`와 본문 `OK`가 나와야 한다.

AWS 콘솔에서 **EC2 → 인스턴스 → 해당 인스턴스 → 보안 → 연결된 보안 그룹 → 인바운드 규칙**을 연다. 인증서 발급 전에 외부에서 HTTP 80으로 웹 루트에 도달할 수 있어야 한다.

| 인바운드 | 허용 출발지 | 사용 목적 |
|---|---|---|
| TCP 80 (HTTP) | `0.0.0.0/0` | 기존 HTTP 시연과 Let’s Encrypt HTTP-01 검증 |
| TCP 443 (HTTPS) | `0.0.0.0/0` | 인증서 적용 후 공개 HTTPS 접속 |
| TCP 22 (SSH) | 실습자 공인 IPv4 한 개(`/32`) | EC2 관리 |

## 2. 무료 서브도메인과 공개 IP 확인

EC2 상세 화면의 **퍼블릭 IPv4**를 확인한다. `sslip.io` 호스트 이름에 해당 주소를 하이픈으로 넣으면 DNS가 그 IPv4를 반환한다. 예를 들어 최초 HTTPS 시연의 `15.135.83.167`은 `aws-ec2-lab-15-135-83-167.sslip.io`로 해석됐다. 새 인스턴스에는 새 퍼블릭 IPv4를 사용한다. [sslip.io DNS와 TLS 설명](https://sslip.io/)

외부 Windows PC의 PowerShell에서 확인한다. `PUBLIC_IPV4` 자리에 현재 EC2의 퍼블릭 IPv4를 넣는다.

```powershell
$ip = 'PUBLIC_IPV4'
$site = "aws-ec2-lab-$($ip.Replace('.', '-')).sslip.io"
Resolve-DnsName $site -Type A
curl.exe -fsSi --max-time 10 "http://$site/health"
```

DNS 결과의 `IPAddress`가 콘솔에 나온 퍼블릭 IPv4와 같고, HTTP 결과가 `200 OK`와 본문 `OK`이면 다음 단계로 진행한다.

## 3. Certbot으로 Let’s Encrypt 인증서 발급

SSH로 접속한 EC2에서 `PUBLIC_IPV4`를 같은 주소로 바꾼다. Certbot의 `webroot` 방식은 기존 Nginx가 서비스하는 디렉터리에 확인용 파일을 넣는다. Let’s Encrypt가 `http://<호스트 이름>/.well-known/acme-challenge/…`를 TCP 80으로 읽어 서버에 대한 제어권을 확인한다. [Let’s Encrypt HTTP-01](https://letsencrypt.org/docs/challenge-types/#http-01-challenge) · [Certbot webroot 사용법](https://eff-certbot.readthedocs.io/en/stable/using.html#webroot)

```bash
ip='PUBLIC_IPV4'
site="aws-ec2-lab-${ip//./-}.sslip.io"
sudo dnf install -y certbot
sudo certbot certonly --webroot -w /usr/share/nginx/html -d "$site"
sudo certbot certificates
```

`certonly`는 인증서를 발급하는 명령이다. Nginx에는 다음 단계에서 연결한다. 일반적인 최초 발급 경로는 `/etc/letsencrypt/live/<호스트 이름>/fullchain.pem`과 `privkey.pem`이다. 기존 인증서가 있는 서버에서는 `certbot certificates` 결과에 표시되는 실제 경로를 사용한다. 개인 키는 서버 안에 보관한다.

## 4. Nginx에 HTTPS 설정 연결

아래 예시는 이 저장소의 `nginx.conf`를 설치한 서버를 기준으로 한다. 앞 단계에서 설정한 `$site`를 같은 SSH 세션에서 사용한다. `fullchain.pem`에는 방문자에게 보낼 인증서 체인이 들어 있고, `privkey.pem`은 Nginx가 TLS 연결에 사용하는 개인 키다. [Nginx HTTPS 설정](https://nginx.org/en/docs/http/configuring_https_servers.html)

```bash
sudo cp -an /etc/nginx/nginx.conf /etc/nginx/nginx.conf.before-https
sudo tee /etc/nginx/peer-demo-https.conf >/dev/null <<EOF
server {
    listen 443 ssl;
    server_name $site;
    ssl_certificate /etc/letsencrypt/live/$site/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/$site/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;
    root /usr/share/nginx/html;
    index index.html;
    charset utf-8;

    location = /health {
        default_type text/plain;
    }

    location / {
        try_files \$uri \$uri/ =404;
    }
}
EOF

if ! sudo grep -Fq 'include /etc/nginx/peer-demo-https.conf;' /etc/nginx/nginx.conf; then
    sudo sed -i '/^http {$/a\    include /etc/nginx/peer-demo-https.conf;' /etc/nginx/nginx.conf
fi
sudo nginx -t && sudo systemctl reload nginx
```

`nginx -t`가 성공한 뒤 EC2 안에서 다음 요청을 실행한다. `--resolve`는 이 요청의 연결 주소만 루프백으로 지정한다. 인증서는 URL에 입력한 서브도메인을 기준으로 검증한다.

```bash
sudo ss -ltn 'sport = :443'
curl --noproxy '*' -fsSi --max-time 10 \
  --resolve "$site:443:127.0.0.1" "https://$site/health"
```

## 5. 외부에서 HTTPS 확인하고 증빙 남기기

EC2에 연결된 보안 그룹의 인바운드에 **HTTPS / TCP 443 / Anywhere-IPv4(`0.0.0.0/0`)**를 추가하고 저장한다. 외부 Windows PC의 PowerShell에서 앞서 설정한 `$site`를 사용한다.

```powershell
curl.exe -fsS --max-time 10 -o NUL -w '%{http_code}\n' "https://$site/"
curl.exe -fsSi --max-time 10 "https://$site/health"
```

홈페이지는 `200`, `/health`는 `200 OK`와 본문 `OK`가 나와야 한다. 브라우저의 인증서 정보에서 발급자가 Let’s Encrypt이고, 인증서의 SAN에 주소창의 호스트 이름이 있는지 확인한다. 11월 29일 실측에서는 발급자 `Let’s Encrypt YE1`과 호스트 이름을 함께 기록했다. [외부 HTTPS·인증서 로그](evidence/sydney-demo-https.txt)

**문제가 생기면**  DNS가 다른 IP를 가리키면 2단계부터 확인한다. EC2 내부 HTTPS는 성공하고 외부에서만 타임아웃되면 해당 보안 그룹의 인바운드와 TCP 443을 먼저 확인한다. 브라우저에 인증서 이름 오류가 표시되면 주소창의 호스트 이름, 인증서 SAN, Nginx `server_name`을 대조한다. [HTTPS 타임아웃 트러블슈팅](troubleshooting.md#시드니-시연-ec2의-외부-https-접속이-타임아웃된-사례)

평가가 끝난 임시 인스턴스는 예약대로 중지하거나 종료한다. 자동 할당 퍼블릭 IPv4가 바뀌면 새 IP에 맞춰 서브도메인과 인증서 적용 절차를 다시 진행한다. 시연이 끝난 주소의 평가에는 저장된 로그를 사용한다.
