# EC2에 웹사이트 배포하기

외부 평가자가 실습자 PC의 SSH 키 없이 웹 서비스에 접속할 수 있는지 확인하는 과제다. 검증 방식은 **B — 외부 PC에서 `GET http://<퍼블릭IPv4>/health`**이다. 통과 조건은 **HTTP 200과 본문 `OK`를 같은 요청에서 확인하는 것**이다. 홈페이지 `/`는 별도로 배포한 한국어 정적 페이지를 제공한다.

평가표 순서대로 읽을 수 있도록 **[동료평가 문항 1~5 답변과 증빙](docs/peer-review.md)**을 정리했다. 구현 증빙, 설계 설명, 네트워크·IAM 개념, 장애 대응·확장·비용 질문, 보너스 수행 여부를 확인할 수 있다.

## 제출 현황

| 제출물 | 열어 볼 자료 | 현재 확인한 범위 |
|---|---|---|
| 아키텍처 1장 | [오리건 배포 아키텍처](docs/architecture.png) · [라우팅 콘솔 기록](docs/evidence/oregon-routing.txt) | 오리건의 Lab VPC, 퍼블릭 서브넷, IGW, 경로표와 실제 EC2 요청 흐름 |
| 외부 접속 증빙 | [응답 화면](docs/evidence/external-health.jpg) · [curl 원본](docs/evidence/external-health.txt) | 방식 B. 2026년 11월 29일 17:32:48 KST에 외부 PC에서 `GET http://184.36.175.65/health` 요청. `HTTP/1.1 200 OK`, 본문 `OK` 및 LF |
| 서버 내부·보안 | [SSH와 서버 내부 결과](docs/evidence/ec2-ssh.txt) · [실제 보안 그룹 규칙](docs/evidence/oregon-security-group.txt) | `ec2-user` SSH 접속, Nginx 활성, 로컬 홈 및 헬스체크 200. HTTP 80 전체 IPv4, SSH 22 개인 IPv4 한 곳 |
| 장애 분석 | [트러블슈팅 보고서](docs/troubleshooting.md) | 실습 역할의 보안 그룹 생성 거부를 해결했다. 아웃바운드 타임아웃과 로컬 404의 원인도 검증했다. |
| 과금 방지 | [정리 체크리스트](docs/cleanup-checklist.md) · [오리건 정리 기록](docs/evidence/oregon-cleanup.txt) | EC2 종료, 루트 EBS 삭제, Elastic IP 미할당 확인. AWS 관리 네트워크는 임시 실습 세션 종료로 반납 |

공개 주소는 **검증 당시 기록**이다. 인스턴스 종료 후 주소가 회수될 수 있으므로 사후 평가는 스크린샷·curl 원본과 인스턴스 ID를 대조한다. 스크린샷은 외부 Windows PC에서 얻은 curl 출력을 그대로 표시한 화면이다.

**원문과 달라진 범위**  과제는 서울 리전을 명시한다. 비용을 피하기로 한 요청에 따라 실제 배포는 AWS Skill Builder 무료 샌드박스가 배정한 오리건(`us-west-2`)에서 했다. 오리건에서는 AWS가 제공한 VPC·서브넷·IGW·보안 그룹 및 임시 실습 역할을 사용했다. 역할의 전체 정책은 확인하지 않았으며, `ec2:CreateSecurityGroup` 거부와 EC2 시작·규칙 편집 성공을 관찰했다. 일반 인터넷 목적지의 아웃바운드는 검증하지 못했고, S3의 Amazon Linux 공개 저장소 HTTPS 200은 확인했다.

**서울에서 직접 구성한 범위**  별도 IAM 사용자 `peer-web-student`로 VPC·서브넷·IGW·경로표·SG·키페어를 생성하고 `RunInstances --dry-run`까지 확인했다. 서울의 EC2는 시작 전 단계에서 중단했다. 이 네트워크의 생성·정리는 별도 실행 기록으로 확인할 수 있다. [서울 네트워크 실측](docs/evidence/aws-network.json) · [서울 시작 전 조회](docs/evidence/pre-launch.json) · [서울 삭제 후 조회](docs/evidence/seoul-cleanup.json)

**오리건 네트워크 실측**  AWS Builder Labs가 제공한 `Lab VPC`는 `10.10.0.0/16`, `Public Subnet 1`은 `10.10.1.0/24`(`us-west-2a`)다. 서브넷에서 연결된 경로표 `rtb-0cb0b8f70afbbaa3e`를 열어 기본 경로의 대상 `igw-0b278257d4bfba0a6`를 확인했다. IGW 목록에서 같은 ID의 상태가 `Attached`이고 대상이 `Lab VPC`임을 확인했다. [오리건 콘솔 조회 기록](docs/evidence/oregon-routing.txt)

## 동료평가를 시작하는 순서

1. 아래 그림에서 방문자의 HTTP 요청과 실습자의 SSH 요청을 각각 따라간다. 서브넷의 기본 경로와 SG의 두 인바운드 규칙을 설명할 수 있는지 본다.
2. 운영 중에는 평가자 자신의 PC에서 외부 URL을 호출한다. 종료 후 평가라면 보존한 **외부 화면의 URL·상태 줄·본문·시각**과 당시 EC2의 퍼블릭 주소 기록을 맞춰 본다. 반환된 IPv4는 재할당될 수 있어 종료 후의 접속은 증거가 될 수 없다.
3. 장애 보고서에서 정상 홈 요청과 실패한 상태 확인 요청이 같은 서버에 들어갔는지 비교한다. 조치 전후에 달라진 한 가지를 짚는다.
4. 정리표에서 사용한 ID와 종료·삭제 후 조회 결과를 확인한다. 단순히 콘솔 목록이 비어 있으면 리전이나 필터를 잘못 선택했을 수 있다.

![외부 방문자와 실습자의 요청이 인터넷 게이트웨이와 보안 그룹을 지나 퍼블릭 서브넷의 EC2로 도달하는 설계](docs/architecture.png)

## 설계와 핵심 개념

| 구성 | 선택과 이유 | 콘솔에서 확인할 항목 |
|---|---|---|
| VPC | 오리건 `10.10.0.0/16`. 실습 자원에 전용 사설 주소 공간을 준다. | VPC ID와 CIDR |
| Public Subnet | `10.10.1.0/24`, `us-west-2a`. EC2 1대를 여기에 뒀다. | EC2의 Subnet ID와 서브넷의 VPC ID |
| Route Table | `10.10.0.0/16 → local`은 VPC 내부 통신, `0.0.0.0/0 → igw-…`는 더 구체적인 경로가 없는 IPv4 목적지에 적용한다. | Routes, Subnet associations의 실제 서브넷 ID |
| Internet Gateway | VPC에 연결한다. 직접 연결한 EC2의 퍼블릭 IPv4와 내부 프라이빗 IPv4 사이 변환을 담당한다. | IGW의 연결 대상이 실습 VPC인지 |
| EC2 / EBS | Amazon Linux 2023 x86_64, `t3.micro` 1대, gp3 8 GiB. 오리건 루트 볼륨은 실습 기본값으로 암호화 미적용, 종료 시 삭제. CPU 크레딧 `standard`. | 인스턴스 유형, AMI, AZ, 퍼블릭 주소, 스토리지 |
| Security Group | ENI에 적용하는 상태 저장 방화벽. 방문자는 `TCP 80 ← 0.0.0.0/0`, 운영자는 `TCP 22 ← 현재 공인 IPv4/32`. 오리건 실습의 아웃바운드는 AWS 관리 접두사 목록과 엔드포인트의 TCP 443으로 제한됐다. | EC2에 붙은 실제 SG의 인바운드와 아웃바운드 |
| IAM | AWS API의 구성·조회·정리 권한을 정한다. 오리건은 `AWSLabsUser…` 임시 역할이다. Nginx는 AWS API를 호출하지 않아 인스턴스 프로파일 없이 실행된다. | 콘솔 오른쪽 위의 역할 이름, 허용·거부된 호출 |
| 웹 서버 | Nginx가 `/`를 `index.html`로, `/health`를 문서 루트의 `health` 파일로 제공한다. | `nginx -t`, `systemctl is-active nginx`, `curl -i` |

**외부 요청의 흐름**  방문자가 EC2의 퍼블릭 IPv4 80번으로 접속한다. IGW가 주소를 매핑하고, 서브넷 NACL과 ENI의 SG가 허용하면 Nginx가 요청을 받는다. 응답은 서브넷 경로표의 기본 경로와 IGW를 거쳐 돌아간다. SG는 연결 상태를 기억해 허용된 연결의 응답을 통과시킨다. 사용자 지정 NACL을 쓰면 응답 방향의 클라이언트 임시 포트도 따로 고려한다. [AWS 인터넷 게이트웨이](https://docs.aws.amazon.com/vpc/latest/userguide/VPC_Internet_Gateway.html) · [SG와 NACL 비교](https://docs.aws.amazon.com/vpc/latest/userguide/infrastructure-security.html)

## 1. 계정과 작업 환경 준비

**교육용 샌드박스에서 시작하기**  확인한 AWS Educate 한국어 *Getting Started with Compute* 과정의 활동은 브라우저 슬라이드형 시뮬레이션이었다. 실제 서버를 실행하는 경로는 AWS Skill Builder → 무료 *Builder Labs: Introduction to AWS Cloud* 플랜 → *Introduction to Amazon EC2* → **Start Lab**이다. 실습에서는 AWS가 미리 만든 Lab VPC와 퍼블릭 서브넷을 제공한다. 임시 실습 계정의 리전과 남은 시간을 확인하고, 서버 검증과 증빙 저장을 끝낸 뒤 **End Lab**으로 종료한다. [무료 실습 플랜 안내](https://builder.aws.com/content/30qQzp5d7l7q8zAuZn41BK0DOIT) · [EC2 실습](https://skillbuilder.aws/learn/9VNGAHHAUU/introduction-to-amazon-ec2/AJZEJRN2BQ)

**개인 계정에서 재현할 때의 비용**  계정 소유자는 Billing에서 플랜, 남은 크레딧·무료 사용량, 만료일을 확인한다. `Free tier eligible` 표시는 리소스 유형의 적격성을 뜻한다. EC2 실행 시간, EBS, 퍼블릭 IPv4와 데이터 전송이 주요 확인 항목이다. [EC2 프리 티어](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ec2-free-tier-usage.html) · [IPv4 요금](https://aws.amazon.com/vpc/pricing/)

**최초 IAM 설정은 계정 소유자가 한 번 진행한다.** 교육기관이 전용 계정이나 역할을 제공하면 그 계정을 우선 사용한다. 개인 계정에서는 아래 작업을 마친 후 실습 계정으로 전환한다.

1. IAM → 정책 → 정책 생성 → JSON에서 [lab-policy.json](infra/lab-policy.json)의 `111122223333`을 **자신의 12자리 AWS 계정 ID로 모두 바꾼 후** 붙여 넣는다. 이름은 `SeoulPeerWebLab`으로 저장한다. 서울 리전 ARN과 `Project=seoul-peer-web` 조건이 적용된다.
2. IAM → 사용자 → 사용자 생성에서 `peer-web-student`에 콘솔 접근을 켠다. 권한 설정의 ‘직접 정책 연결’에서 `SeoulPeerWebLab`을 선택한다. 아래 CLI 로그인 방식을 사용하면 `SignInLocalDevelopmentAccess`도 연결한다. 최초 암호 변경을 선택하면 AWS가 자기 암호 변경용 정책 `IAMUserChangePassword`를 붙인다.
3. 완료 화면에서 본인이 콘솔 로그인 URL과 임시 암호를 보관한다. 실습 사용자로 처음 로그인해 암호를 변경한다. 루트·관리자 권한과 장기 액세스 키가 실습에 필요하지 않다. 계정 ID, 암호, 토큰, SSH 개인 키는 제출물에서 제외한다. [IAM 사용자 생성](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_users_create.html) · [AWS CLI 임시 인증](https://docs.aws.amazon.com/signin/latest/userguide/command-line-sign-in.html)

**정책을 설명할 때** `Describe…` 작업은 서울에서 조회를 허용한다. 생성 시에는 지정 태그를 요청해야 하며, 기존 자원의 연결·변경·삭제는 실습 태그로 제한된다. `RunInstances`는 AMI, ENI, 서브넷, SG, 키페어, 볼륨, 인스턴스를 따로 검사하므로 정책문도 나눴다. 허용 유형은 `t3.micro`, 볼륨은 8 GiB 암호화 gp3다. EC2 권한은 `SeoulPeerWebLab`, CLI 임시 로그인은 `SignInLocalDevelopmentAccess`가 담당한다. S3·RDS·IAM 권한 부여·역할 전달 작업은 실습 정책에 없다. 같은 계정에서 여러 학생이 실습하면 각자 별도 계정 또는 별도 프로젝트 태그와 정책을 사용해야 서로의 자원과 구분된다. [EC2 정책 예시](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ExamplePolicies_EC2.html)

교육기관의 허용 리전이 서울과 다르면 아래 명령의 `AWS_REGION`을 해당 값으로 지정한다. 자체 정책을 배포하는 계정에서는 `infra/lab-policy.json`의 서울 리전 문자열도 같은 값으로 바꾼다. 기관이 역할을 미리 발급했다면 기존 정책을 수정하지 않고 허용 범위부터 확인한다.

## 2. 전용 네트워크와 EC2 생성하기

전용 VPC를 직접 만들 권한이 있는 계정에서 아래 CLI 절차를 사용한다. 무료 Builder Labs 실습은 같은 절의 **교육 콘솔에서 같은 웹 사이트 배포하기**부터 진행한다.

아래 코드 블록은 **내 PC의 Git Bash** 기준이다. 압축을 풀고 `README.md`와 `infra/`가 보이는 폴더에서 시작한다. AWS CLI v2.32 이상, Git Bash, `ssh`·`scp`, `curl`을 준비한다. `aws login`은 브라우저 인증을 거친 임시 세션을 만든다. 기존에 기관에서 배포한 단기 자격 증명 프로파일을 쓰는 경우에는 그 프로파일을 선택한다. [AWS CLI 설치](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html)

```bash
export AWS_PROFILE=peer-web-lab AWS_REGION=ap-northeast-2 AWS_PAGER=""
aws --version
aws login --profile "$AWS_PROFILE" --region "$AWS_REGION"
aws sts get-caller-identity --query Arn --output text
```

ARN 끝이 `user/peer-web-student` 또는 기관 지정 실습 역할인지 확인한다. 허용될 SSH 출발지 주소는 **SSH를 실행할 동일 PC·동일 VPN 상태**에서 구한다. 키 디렉터리는 제출 폴더 바깥에 둔다. 같은 이름의 키가 이미 있으면 새로 덮어쓰지 않는다.

```bash
mkdir -p ../peer-lab-private
KEY=../peer-lab-private/seoul-peer-key
if [[ ! -e "$KEY" && ! -e "$KEY.pub" ]]; then ssh-keygen -t ed25519 -f "$KEY" -C peer-web-lab; fi
MY_IP=$(curl -4fsS https://checkip.amazonaws.com | tr -d '\r\n')
printf 'SSH source: %s/32\n' "$MY_IP"
bash infra/provision.sh "$MY_IP/32" "$KEY.pub" ../peer-lab-private/run
source ../peer-lab-private/run/state.env
```

[배포 스크립트](infra/provision.sh)는 프리 티어 적격 AMI·유형과 가용 영역을 조회한다. 화면의 호출자·리전·SSH 소스를 확인하고 `CREATE`를 입력하면 다음 순서로 자원을 생성한다.

1. 전용 VPC와 서브넷 생성 → IGW를 VPC에 연결.
2. 사용자 지정 경로표에 기본 경로를 만든 뒤 서브넷에 **명시적으로 연결**.
3. 별도 SG에 HTTP와 제한된 SSH 규칙을 생성 → PC에서 만든 **공개 키**를 EC2 키페어로 등록.
4. 해당 서브넷에 EC2 한 대를 시작하면서 퍼블릭 IPv4 할당을 명시. 상태 검사 후 자원 ID를 `state.env`에 기록한다. 중간에 실패해도 그때까지 받은 ID가 남는다. 새로 실행하기 전에 실패한 호출과 태그 자원을 확인한다.

### 교육 콘솔에서 같은 웹 사이트 배포하기

1. 실습 페이지에서 **Open Console**을 누르고 화면 오른쪽 위에서 실습이 지정한 리전을 확인한다. 이 실행의 리전은 미국 서부 오리건(`us-west-2`)이다. EC2 → 인스턴스 시작에서 Amazon Linux 2023 x86_64, `t3.micro`, gp3 8 GiB를 선택한다.
2. 네트워크 설정에서 `Lab VPC` → `Public Subnet 1` → 퍼블릭 IPv4 자동 할당 활성화를 선택한다. 기존 그룹인 `Web Server security group`을 연결한다. 시작 후 해당 그룹의 인바운드 규칙을 편집하여 **HTTP TCP 80**은 **위치 무관 IPv4**, **SSH TCP 22**는 **내 IP**로 추가한다. 저장 후 EC2의 보안 탭에서 두 규칙을 확인한다.
3. PC에서 `python scripts/make-user-data.py ../peer-lab-private/seoul-peer-key.pub ../peer-lab-private/user-data.sh`를 실행한다. 키가 없다면 먼저 위의 `ssh-keygen` 명령으로 만든다. 생성기는 공개 키와 현재 제출본의 HTML, Nginx 설정, `health`, 설치 스크립트를 묶는다. EC2 키 페어 드롭다운에서 ‘키 페어 없이 계속’을 선택하고, 부팅 스크립트가 `ec2-user`의 `authorized_keys`에 공개 키를 등록한다.
4. **고급 세부 정보 → 사용자 데이터**에 생성한 파일을 올리거나 전문을 붙여 넣는다. 첫 줄은 `#!/bin/bash`다. ‘사용자 데이터가 이미 base64로 인코딩되어 있음’은 선택하지 않는다. 스크립트 안에서 웹 파일 묶음만 인코딩했다. 시작 후 SSH에서 `sudo cloud-init status --wait`와 `sudo tail -n 40 /var/log/cloud-init-output.log`로 설치 결과를 확인한다.

## 3. SSH 접속과 Nginx 설치

첫 SSH 연결 시 표시되는 호스트 키 지문을 EC2 콘솔 → 인스턴스 → 작업 → 모니터링 및 문제 해결 → 시스템 로그의 `SSH HOST KEY FINGERPRINTS`와 비교한다. AL2023의 기본 사용자 이름은 `ec2-user`다. Windows에서 키 권한 오류가 나면 해당 개인 키 파일에 대한 자신의 읽기 권한만 남긴 후 재시도한다. 교육 콘솔에서 사용자 데이터로 설치했다면 아래에서 첫 SSH 연결 확인 후 `scp`와 설치 명령을 건너뛰고 SSH 셸의 검증 명령으로 진행한다. `PUBLIC_IP`는 새 EC2의 현재 주소, `KEY`는 공개 키에 대응하는 내 PC의 개인 키 파일 경로다.

```bash
ssh -i "$KEY" "ec2-user@$PUBLIC_IP" 'hostname; id -un'
scp -i "$KEY" -r web "ec2-user@$PUBLIC_IP:~/"
ssh -i "$KEY" "ec2-user@$PUBLIC_IP" 'sudo bash ~/web/install.sh'
ssh -i "$KEY" "ec2-user@$PUBLIC_IP"
```

이제 **EC2 셸**에서 다음을 실행한다. 설치 스크립트는 `dnf install nginx`, 설정 검사, 파일 설치, 서비스 자동 시작을 처리한다. 기존 패키지 기본 설정은 `/etc/nginx/nginx.conf.pre-peer-lab`에 보관한다.

```bash
date -Is
systemctl is-active nginx
systemctl is-enabled nginx
sudo nginx -t
sudo ss -lntp | grep ':80 '
curl -sS -o /dev/null -w 'GET / -> %{http_code}\n' http://localhost/
curl -sS -i http://localhost/health
curl -4fsS --max-time 10 -o /dev/null -w 'outbound HTTPS -> %{http_code}\n' https://example.com/
exit
```

판정값은 서비스 `active`·`enabled`, 모든 IPv4 주소의 80번 리스너, 홈 `200`, 헬스 `200`와 `OK`, 지정한 외부 HTTPS 목적지의 `200`이다. 오리건 실습에서 `example.com`은 연결 타임아웃이었고, AWS 패키지 저장소에서 `200`을 확인했다. [EC2 내부 실측](docs/evidence/ec2-ssh.txt)

## 4. 외부 증빙 채취

**SSH에서 나온 내 PC** 또는 다른 네트워크의 평가자 PC에서 실행한다. `curl -I`는 HEAD 요청이므로 `-i`로 GET 응답 헤더와 본문을 함께 남긴다. AWS 외부 증빙에는 실습 퍼블릭 IP가 들어가야 한다.

```bash
URL="http://$PUBLIC_IP/health"
date -Is
printf 'External GET %s\n' "$URL"
curl --noproxy '*' --connect-timeout 5 --max-time 12 -sS -i "$URL"
```

- 증빙 화면에는 **실제 URL·시각·HTTP 상태 줄·빈 줄 아래의 `OK`**가 함께 보여야 한다. 이번 실행은 저장한 요청 결과를 스크린샷으로 남겼다. [외부 접속 스크린샷](docs/evidence/external-health.jpg)
- README 맨 위 표에 검증 당시 URL·시각과 화면 링크를 기록한다. 개인 SSH 출발지, 콘솔 계정 번호, 토큰은 공유 화면에서 가린다.
- 무료 사용 범위를 지키려면 실습 검증을 마친 뒤 [정리 절차](docs/cleanup-checklist.md)를 진행한다. 실시간 동료 시연이 필요하면 정리 전에 시연하고 그 시각을 함께 기록한다.

같은 검사를 한 번의 요청으로 자동 판정하려면 외부 PC에서 `bash scripts/verify-external.sh "$PUBLIC_IP"`를 실행한다. [검증 스크립트](scripts/verify-external.sh)는 응답 코드와 본문의 3바이트(`OK` + 줄바꿈)를 검사하고 실패하면 종료 코드 1을 반환한다.

## 동료평가 예상 질문

| 동료가 물을 질문 | 답변과 직접 보여 줄 근거 |
|---|---|
| 무엇이 서브넷을 퍼블릭으로 만드나요? | 연결된 라우팅 테이블의 `0.0.0.0/0 → IGW` 경로다. 서브넷 이름에 public을 붙이는 것만으로는 경로가 바뀌지 않는다. 실제 association을 보여 준다. |
| 퍼블릭 서브넷이면 모든 인스턴스에 접속할 수 있나요? | 이 IPv4 설계에서는 퍼블릭 IPv4, IGW 연결, SG·NACL 허용, 올바른 포트에서 수신하는 프로세스가 함께 필요하다. EC2 Networking 탭과 `ss -lntp`를 보여 준다. |
| 서버가 자기 퍼블릭 IP를 인터페이스에 설정하나요? | 게스트 OS에서 보통 프라이빗 IPv4가 보인다. IGW가 퍼블릭 주소를 매핑한다. EC2 콘솔의 두 주소와 `ip -4 addr` 출력을 비교한다. |
| 경로표와 SG에 똑같이 나온 `0.0.0.0/0`은 같은 뜻인가요? | 모든 IPv4 주소를 나타내지만 필드가 다르다. 경로표에서는 **목적지**, HTTP 인바운드 규칙에서는 **출발지**다. SG의 포트 조건은 TCP 80으로 제한된다. |
| AWS 콘솔에 로그인할 수 있으면 SSH도 되나요? | IAM은 AWS API 호출을 제어한다. SSH는 SG의 22번 출발지 허용, 인스턴스의 SSH 서비스, OS 사용자, 대응하는 개인 키가 필요하다. |
| SSH에서 `/32`를 쓴 이유는요? | IPv4 주소 하나를 허용한다. 공유기나 VPN 뒤에서는 서버가 보는 공인 출구 주소가 기준이다. 주소가 바뀌면 해당 규칙만 갱신한다. |
| 외부 `/health`가 200이면 무엇을 확인했나요? | 그 시점에 외부에서 퍼블릭 주소로 HTTP 요청이 도달했고 올바른 파일이 반환됐음을 보여 준다. 단순 정적 헬스체크여서 데이터베이스나 후속 업무 기능까지 검사하지는 않는다. |
| 외부 방문은 되는데 EC2에서 일반 인터넷이 타임아웃된 이유는요? | 허용된 인바운드 연결의 응답은 SG가 상태에 따라 통과시킨다. EC2가 새로 시작하는 연결에는 아웃바운드 규칙이 적용된다. 오리건 그룹에 AWS 목적지용 TCP 443만 있었고, S3 미러 목록은 200이었다. |
| `localhost`는 200인데 외부에서 응답이 없으면요? | 현재 퍼블릭 IP → 서브넷 연결·기본 경로·IGW → 실제 SG와 NACL → 리스너 바인딩 순으로 대조한다. 같은 시각 access.log에 기록이 있는지 확인한다. |
| `/`는 200, `/health`는 404라면 80번을 더 열어야 하나요? | 같은 클라이언트에서 같은 포트로 HTTP 응답을 이미 받았다. 문서 루트·파일 배치·서버 블록을 확인한다. 이번 로컬 실측에서 누락된 `health` 파일을 복구하자 200이 됐다. |
| IAM 조회에 `Resource: "*"`가 있는 이유는요? | 개별 ARN 지정을 지원하지 않는 목록/조회 호출을 수행하기 위해 사용한다. 조회 액션을 열거하고 서울 리전 조건을 둔다. 변경·종료에는 별도의 ARN·태그 제약이 있다. |
| 왜 NAT Gateway나 EIP를 쓰지 않았나요? | 이 과제는 퍼블릭 EC2 한 대가 직접 외부 요청을 받는 구성이다. 자동 할당 IPv4와 IGW로 충족되며 NAT Gateway나 고정 주소 유지 비용을 추가할 이유가 없다. 자동 할당 IPv4도 과금 대상으로 확인한다. |
| EC2를 중지하면 정리가 끝난 건가요? | 중지된 인스턴스의 EBS는 남는다. 종료 상태, 루트 볼륨 소멸, EIP 할당 여부, 네트워크 삭제까지 ID별로 확인한다. 직후 Billing 숫자만으로 판단하기는 어렵다. |
| 가용 영역 장애나 HTTPS도 대응하나요? | 단일 AZ·단일 EC2가 이번 필수 범위다. AZ 장애 시 서비스가 중단되고 HTTP는 전송 내용을 암호화하지 않는다. HTTPS·Docker 보너스는 이 구성에서 선택하지 않았다. |

**1분 시연 순서**  그림에서 ‘외부 PC → IGW → SG → Nginx’를 짚고, 외부 `curl -i`로 결과를 보여 준다. 이어 SG의 80/22 소스 차이, 장애 로그의 404→200, 종료 후 볼륨·VPC 조회 결과를 차례로 설명한다.
