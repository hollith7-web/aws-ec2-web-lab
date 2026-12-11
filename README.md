# EC2에 웹사이트 배포하기

외부 평가자가 실습자 PC의 SSH 키 없이 웹 서비스에 접속할 수 있는지 확인하는 과제다. 검증 방식은 **B — 외부 PC에서 `GET http://<퍼블릭IPv4>/health`**이다. 통과 조건은 **HTTP 200과 본문 `OK`를 같은 요청에서 확인하는 것**이다. 홈페이지 `/`는 별도로 배포한 한국어 정적 페이지를 제공한다.

**[동료평가 질답표 · AWS 처음 배우는 사람용](docs/peer-review.md)**에서 기본 용어부터 시작한다. 평가표 1~5의 문항마다 말로 답할 예시와 실제 증빙을 연결했다. 평가 직전에 읽을 1분 답변도 포함했다.

**[동료평가 #16 보완 리포트](docs/item16-scaling-and-cost.md)**에서 시연 EC2의 HTTP 응답시간·CPU·네트워크 원본, ALB 확장 판단, AWS Cost Explorer 내보내기 및 비용 추적 절차를 확인할 수 있다.

## 제출 현황

2026년 11월 29일, AWS Free 프로젝트의 시드니 리전(`ap-southeast-2`)에서 **같은 계정의 최소권한 역할로 전용 VPC부터 직접 만들고, 그 안에 EC2 한 대를 배포**했다. 계정의 Free 플랜과 시작 전 잔여 크레딧 $100을 확인했다. 과제 원문의 서울 리전은 비용 조건에 따라 변경한 항목이다. 이 계정에서 VPC 생성 권한을 검사했을 때 시드니는 `DryRunOperation`, 서울은 조직 서비스 제어 정책(SCP)의 명시적 거부로 `UnauthorizedOperation`을 반환했다. [AWS 프로젝트 리전 규칙](https://docs.aws.amazon.com/accounts/latest/reference/project-regions.html)

| 제출물 | 확인할 결과 |
|---|---|
| 네트워크·구성도 | 새 VPC·서브넷·IGW·경로표·보안 그룹의 실제 연결 및 EC2 배치. [아키텍처](docs/architecture.png) · [시드니 인벤토리](docs/evidence/sydney-inventory.txt) |
| 외부 접속 | **방식 B**, 검증 당시 `http://13.211.222.23/health`의 `200 OK`와 3바이트 `OK\n`. [외부 응답 화면](docs/evidence/sydney-health.jpg) · [curl 원본](docs/evidence/sydney-external-health.txt) |
| SSH·내부 및 아웃바운드 | SSH `ec2-user`, 호스트 키 대조, Nginx 활성, 내부 `localhost/` 200, 외부 `https://example.com/` 200. [EC2 내부 기록](docs/evidence/sydney-host.txt) |
| 최소권한 | AWS가 발급한 프로젝트 세션에서 전용 `PeerSydneyWebLab` 역할을 준비하고, 실제 생성·삭제 작업은 그 제한 역할로 실행. [IAM 역할과 권한 사용 절차](docs/sydney-iam.md) · [IAM 검증](docs/evidence/sydney-iam.txt) |
| 장애 및 정리 | 리전과 태그 조건에 따른 실제 권한 검사, EC2·EBS·EIP·IGW·VPC 종료·삭제·미할당 근거. [트러블슈팅](docs/troubleshooting.md) · [정리 체크리스트](docs/cleanup-checklist.md) |
| HTTPS 보너스 | 별도 시드니 시연 EC2에 무료 서브도메인과 Let’s Encrypt 인증서를 적용했다. 외부 HTTPS 홈페이지와 `/health`에서 200을 확인했다. [검증 원본](docs/evidence/sydney-demo-https.txt) |
| Docker 보너스 | Nginx 컨테이너의 호스트 80 → 컨테이너 80과 내부·외부 응답 확인. [Docker 실행 화면](docs/evidence/sydney-docker.jpg) · [컨테이너 외부 응답 화면](docs/evidence/sydney-docker-health.jpg) |

**[시드니 실습 재현 절차](docs/sydney-run.md)**에 계정·IAM 역할 준비부터 배포, 검증, 정리 명령을 담았다. 외부 스크린샷은 실습 PC가 실행한 curl의 저장된 출력을 표시한다. IP는 당시 검증용 기록이며, 종료 후 사후 평가에서는 저장된 증빙을 사용한다.

이전 서울의 네트워크 구성과 오리건 교육용 배포 기록도 보존했다. [서울 구성 기록](docs/evidence/aws-network.json) · [오리건 외부 응답](docs/evidence/external-health.txt)

## 보너스 1 · HTTPS 적용

2026년 11월 29일, 시드니의 하루 시연 EC2(`i-05981fc2b174d472d`)에 아래 설정을 적용했다.

1. 무료 [sslip.io DNS](https://sslip.io/)에서 `aws-ec2-lab-15-135-83-167.sslip.io`의 A 레코드가 시연 EC2 퍼블릭 IPv4인 `15.135.83.167`을 반환하는지 확인했다.
2. Certbot의 웹 루트 방식으로 HTTP-01 검증을 완료하고, Let’s Encrypt 인증서의 전체 체인과 개인 키를 Nginx의 TLS 설정에 연결했다. 외부 PC에서 인증서의 호스트 이름과 발급자(Let’s Encrypt YE1)를 확인했다.
3. 시연 EC2 보안 그룹에 IPv4 전체에서 들어오는 HTTPS(TCP 443)를 허용했다. 기존 HTTP 80은 필수 과제의 원래 검증을 위해 유지했다.
4. 외부 PC에서 인증서 검증을 켠 상태로 HTTPS 홈페이지와 `/health`를 요청했다. 둘 다 `200`을 반환했고 `/health` 본문은 `OK`였다. [DNS·HTTPS 응답·인증서 원본](docs/evidence/sydney-demo-https.txt)

시연 당시 홈페이지 주소는 `https://aws-ec2-lab-15-135-83-167.sslip.io/`였다. 시연 EC2의 자동 종료 예정은 **2026-11-30 19:39:52 KST**다. 종료 후에는 퍼블릭 IP가 재할당될 수 있으므로 저장된 검증 기록으로 평가한다.

[HTTPS 상세 적용 절차](docs/sydney-https.md) · [외부 HTTPS 타임아웃 트러블슈팅](docs/troubleshooting.md#시드니-시연-ec2의-외부-https-접속이-타임아웃된-사례)

## 동료평가를 시작하는 순서

1. 아래 그림에서 방문자의 HTTP 요청과 실습자의 SSH 요청을 각각 따라간다. 서브넷의 기본 경로와 SG의 두 인바운드 규칙을 설명할 수 있는지 본다.
2. 운영 중에는 평가자 자신의 PC에서 외부 URL을 호출한다. 종료 후 평가라면 보존한 **외부 화면의 URL·상태 줄·본문·시각**과 당시 EC2의 퍼블릭 주소 기록을 맞춰 본다. 반환된 IPv4는 재할당될 수 있어 종료 후의 접속은 증거가 될 수 없다.
3. 장애 보고서에서 정상 홈 요청과 실패한 상태 확인 요청이 같은 서버에 들어갔는지 비교한다. 조치 전후에 달라진 한 가지를 짚는다.
4. 정리표에서 사용한 ID와 종료·삭제 후 조회 결과를 확인한다. 단순히 콘솔 목록이 비어 있으면 리전이나 필터를 잘못 선택했을 수 있다.
5. [#16 보완 리포트](docs/item16-scaling-and-cost.md)에서 평상시와 부하 증가 구간의 측정값을 비교하고, 비용 추정과 AWS 화면에서 조회한 금액을 각각 확인한다.

![외부 방문자와 실습자의 요청이 인터넷 게이트웨이와 보안 그룹을 지나 퍼블릭 서브넷의 EC2로 도달하는 설계](docs/architecture.png)

## 설계와 핵심 개념

| 구성 | 선택과 이유 | 콘솔에서 확인할 항목 |
|---|---|---|
| VPC | 시드니 `10.81.0.0/16`. 실습 자원에 전용 사설 주소 공간을 준다. | VPC ID와 CIDR |
| Public Subnet | `10.81.1.0/24`, `ap-southeast-2a`. EC2 1대를 여기에 뒀다. | EC2의 Subnet ID와 서브넷의 VPC ID |
| Route Table | `10.81.0.0/16 → local`은 VPC 내부 통신, `0.0.0.0/0 → igw-…`는 더 구체적인 경로가 없는 IPv4 목적지에 적용한다. | Routes, Subnet associations의 실제 서브넷 ID |
| Internet Gateway | VPC에 연결한다. 직접 연결한 EC2의 퍼블릭 IPv4와 내부 프라이빗 IPv4 사이 변환을 담당한다. | IGW의 연결 대상이 실습 VPC인지 |
| EC2 / EBS | Amazon Linux 2023 x86_64, `t3.micro` 1대, gp3 8 GiB. 루트 볼륨 암호화 및 종료 시 삭제. CPU 크레딧 `standard`. | 인스턴스 유형, AMI, AZ, 퍼블릭 주소, 스토리지 |
| Security Group | ENI에 적용하는 상태 저장 방화벽. 방문자는 `TCP 80 ← 0.0.0.0/0`, 운영자는 `TCP 22 ← 현재 공인 IPv4/32`. 시드니에서는 `example.com` HTTPS 아웃바운드 200을 확인했다. | EC2에 붙은 실제 SG의 인바운드와 아웃바운드 |
| IAM | AWS API의 구성·조회·정리 권한을 정한다. 시드니는 리전·리소스 태그·인스턴스 유형 제한을 둔 임시 역할 `PeerSydneyWebLab`을 사용했다. Nginx는 AWS API를 호출하지 않아 인스턴스 프로파일 없이 실행된다. | 콘솔 오른쪽 위의 역할 이름, 허용·거부된 호출 |
| 웹 서버 | Nginx가 `/`를 `index.html`로, `/health`를 문서 루트의 `health` 파일로 제공한다. | `nginx -t`, `systemctl is-active nginx`, `curl -i` |

**외부 요청의 흐름**  방문자가 EC2의 퍼블릭 IPv4 80번으로 접속한다. IGW가 주소를 매핑하고, 서브넷 NACL과 ENI의 SG가 허용하면 Nginx가 요청을 받는다. 응답은 서브넷 경로표의 기본 경로와 IGW를 거쳐 돌아간다. SG는 연결 상태를 기억해 허용된 연결의 응답을 통과시킨다. 사용자 지정 NACL을 쓰면 응답 방향의 클라이언트 임시 포트도 따로 고려한다. [AWS 인터넷 게이트웨이](https://docs.aws.amazon.com/vpc/latest/userguide/VPC_Internet_Gateway.html) · [SG와 NACL 비교](https://docs.aws.amazon.com/vpc/latest/userguide/infrastructure-security.html)

## 과제 재현

1. AWS 콘솔에서 Free 플랜과 크레딧, 프로젝트가 제공하는 리전을 확인하고 CLI 인증을 준비한다.
2. 임시 실습 역할에 리전·태그·EC2 유형을 제한한 정책을 연결한다. 역할을 맡은 뒤 자체 VPC, 서브넷, IGW, 기본 경로, SG, 키페어, EC2 순서로 배포한다.
3. EC2 콘솔의 ED25519 호스트 지문을 대조하고 SSH로 접속한다. Nginx를 설치해 내부와 외부에서 검사한다. Docker 보너스는 같은 EC2에서 컨테이너로 전환해 별도로 검증한다.
4. 증빙을 저장한 뒤 EC2 종료, EBS 삭제, EIP 미할당, IGW·VPC 삭제를 확인하고 마지막에 임시 IAM 역할을 정리한다.

복사해서 실행할 명령과 주의할 조건은 [시드니 실행 절차](docs/sydney-run.md)를 사용한다.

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
| 외부 방문은 되는데 EC2에서 일반 인터넷이 타임아웃된 이유는요? | 허용된 인바운드 연결의 응답은 SG가 상태에 따라 통과시킨다. EC2가 새로 시작하는 연결에는 아웃바운드 규칙이 적용된다. 오리건 교육 실습에서 관찰한 증상이다. 최종 시드니 실행에서는 `example.com`의 HTTPS 200도 확인했다. |
| `localhost`는 200인데 외부에서 응답이 없으면요? | 현재 퍼블릭 IP → 서브넷 연결·기본 경로·IGW → 실제 SG와 NACL → 리스너 바인딩 순으로 대조한다. 같은 시각 access.log에 기록이 있는지 확인한다. |
| `/`는 200, `/health`는 404라면 80번을 더 열어야 하나요? | 같은 클라이언트에서 같은 포트로 HTTP 응답을 이미 받았다. 문서 루트·파일 배치·서버 블록을 확인한다. 로컬 장애 재현에서 누락된 `health` 파일을 설치하자 200이 됐다. |
| IAM 조회에 `Resource: "*"`가 있는 이유는요? | 개별 ARN 지정을 지원하지 않는 목록/조회 호출을 수행하기 위해 사용한다. 조회 액션을 열거하고 시드니 리전 조건을 둔다. 변경·종료에는 별도의 ARN·태그 제약이 있다. |
| 왜 NAT Gateway나 EIP를 쓰지 않았나요? | 이 과제는 퍼블릭 EC2 한 대가 직접 외부 요청을 받는 구성이다. 자동 할당 IPv4와 IGW로 충족되며 NAT Gateway나 고정 주소 유지 비용을 추가할 이유가 없다. 자동 할당 IPv4도 과금 대상으로 확인한다. |
| EC2를 중지하면 정리가 끝난 건가요? | 중지된 인스턴스의 EBS는 남는다. 종료 상태, 루트 볼륨 소멸, EIP 할당 여부, 네트워크 삭제까지 ID별로 확인한다. 직후 Billing 숫자만으로 판단하기는 어렵다. |
| 가용 영역 장애나 HTTPS도 대응하나요? | 단일 AZ·단일 EC2가 이번 필수 범위다. AZ 장애 시 서비스가 중단되고 HTTP는 전송 내용을 암호화하지 않는다. Docker는 최초 제출 EC2에서 검증했다. 별도 시연 EC2에서는 Nginx에 Let’s Encrypt 인증서를 적용하고 HTTPS 외부 접속을 검증했다. [HTTPS 증빙](docs/evidence/sydney-demo-https.txt) |

**1분 시연 순서**  그림에서 ‘외부 PC → IGW → SG → Nginx’를 짚고, 외부 `curl -i`로 결과를 보여 준다. 이어 SG의 80/22 소스 차이, 장애 로그의 404→200, 종료 후 볼륨·VPC 조회 결과를 차례로 설명한다.
