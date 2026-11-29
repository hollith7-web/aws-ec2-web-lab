# 동료평가 문항별 답변과 증빙

평가표 항목 1~5 순서다. 제출 기준은 AWS Free 계정의 **시드니 직접 구축 실행**이다. [README](../README.md)

## 항목 1 · 구현과 증빙

| 문항 | 설명과 근거 |
|---|---|
| VPC·퍼블릭 서브넷·IGW·기본 경로가 있는가? | 같은 계정에서 VPC `10.81.0.0/16`, 서브넷 `10.81.1.0/24`(`ap-southeast-2a`), IGW, 사용자 지정 경로표를 직접 만들었다. 서브넷과 연결된 경로표의 `0.0.0.0/0 → IGW` 상태가 `active`였고, IGW의 연결 대상과 EC2의 VPC가 일치했다. [구성도](architecture.png) · [AWS 조회 기록](evidence/sydney-inventory.txt) |
| EC2에 SSH로 접속하고 웹 서버를 실행했는가? | EC2 시스템 로그의 ED25519 호스트 지문을 대조한 뒤 `ec2-user`로 접속했다. Nginx가 활성 상태였고 서버 내부 `http://localhost/`와 외부 목적지 `https://example.com/`이 200을 반환했다. [서버 내부 기록](evidence/sydney-host.txt) |
| 보안 그룹은 필요한 포트만 열었는가? | 실제 EC2에 붙은 SG의 인바운드는 **HTTP 80 전체 IPv4**, **SSH 22 실습 PC 공인 IPv4 한 개(/32)**다. SSH 주소는 증빙에서 가렸다. [SG 조회](evidence/sydney-inventory.txt) |
| 외부 접속을 A 또는 B 중 선택해 검증했는가? | **B**. 시드니 EC2와 별개인 Windows PC에서 검증 당시 주소 `http://13.211.222.23/health`로 GET을 실행해 같은 요청에서 **200 OK**와 본문 **OK + LF**를 확인했다. 인스턴스 종료 후에는 저장된 증빙으로 확인한다. [증빙 화면](evidence/sydney-health.jpg) · [실행 원본](evidence/sydney-external-health.txt) |
| EC2·EBS·EIP·IGW·VPC 정리를 확인할 수 있는가? | EC2 종료와 루트 볼륨 소멸, 별도 EIP 미할당, IGW 및 VPC 삭제 뒤 ID별 빈 조회를 확인했다. [정리표](cleanup-checklist.md) · [AWS 정리 결과](evidence/sydney-cleanup.txt) |

## 항목 2 · 설계와 실행을 설명하는 답변

### 외부 → IGW → Subnet → EC2 흐름은 어떻게 이어지는가?

“방문자가 EC2의 퍼블릭 IPv4 80번으로 요청합니다. VPC의 IGW가 퍼블릭 주소를 EC2의 프라이빗 주소에 매핑합니다. 퍼블릭 서브넷의 NACL과 EC2 네트워크 인터페이스의 SG가 허용하면 Nginx가 요청을 받습니다. 응답의 목적지는 방문자의 IP라 서브넷의 기본 경로를 통해 IGW로 나갑니다. SG는 허용된 연결의 응답을 기억해 통과시킵니다.” [배포 아키텍처](architecture.png) · [AWS 인터넷 게이트웨이](https://docs.aws.amazon.com/vpc/latest/userguide/VPC_Internet_Gateway.html)

### 어떤 기준으로 보안 그룹 규칙을 최소화했는가?

“서비스 방문과 서버 관리에 필요한 통신을 각각 적었습니다. 방문은 HTTP 80만 외부 IPv4에 허용했고, 관리는 SSH 22를 담당 PC 한 곳으로 좁혔습니다. HTTPS, DB, 전체 포트를 위한 인바운드 규칙은 만들지 않았습니다. 인스턴스에 실제 붙은 그룹에서 포트와 출발지를 대조했습니다.” [연결된 SG 기록](evidence/sydney-inventory.txt)

### 외부 검증은 왜 B를 선택했고 어떻게 구성했는가?

“페이지 모양 대신 **응답 코드와 본문을 누구나 같은 기준으로 비교**할 수 있어 B를 선택했습니다. Nginx의 `location = /health`는 문서 루트에 배치한 정적 `health` 파일을 제공합니다. 정상 결과는 상태 코드 200과 `OK\n`입니다. 첫 번째 검사는 EC2 내부의 `localhost`에서, 두 번째는 외부 Windows PC의 퍼블릭 IPv4에서 했습니다. 외부 스크립트는 GET 결과의 상태 코드와 본문 3바이트를 한 요청에서 비교합니다.” [Nginx 설정](../web/nginx.conf) · [외부 검사 스크립트](../scripts/verify-external.sh) · [검증 결과](evidence/sydney-external-health.txt)

### 리소스 추적과 정리에 어떤 기준을 사용했는가?

시드니에서는 `Project=sydney-peer-web` 태그와 실행별 `Name`으로 자원을 찾고, 단계마다 `state.env`에 ID를 기록했다. 리전·VPC ID·인스턴스 ID를 대조하고, 종료 후 동일한 ID로 다시 조회했다. [배포 스크립트](../infra/provision.sh) · [정리 기록](evidence/sydney-cleanup.txt)

## 항목 3 · 핵심 개념을 설명하는 답변

### 퍼블릭 서브넷에 `0.0.0.0/0 → IGW`가 왜 필요한가?

“경로표는 패킷을 보낼 다음 대상을 결정합니다. 외부 방문자 주소가 VPC CIDR에 속하지 않고 더 구체적인 경로도 없다면, `0.0.0.0/0`이 매칭되어 IGW로 전달됩니다. `10.81.0.0/16 → local`은 이보다 구체적인 VPC 내부 통신에 쓰입니다. 이번의 직접 퍼블릭 IPv4 접속에는 서브넷의 실제 경로표 연결, VPC의 IGW 연결, EC2의 퍼블릭 IPv4와 허용 규칙이 함께 필요합니다.” 경로표의 `0.0.0.0/0`은 **목적지**, HTTP 인바운드에 쓴 같은 표기는 **출발지**다. [AWS 인터넷 게이트웨이](https://docs.aws.amazon.com/vpc/latest/userguide/VPC_Internet_Gateway.html)

### SG와 IAM의 책임 범위 차이와 최소 권한의 목적은 무엇인가?

“**SG는 네트워크 연결**을 포트·프로토콜·주소로 통제합니다. **IAM은 AWS 작업**을 누가 어떤 리소스에 어떤 조건으로 호출할 수 있는지 결정합니다. 예를 들어 SG가 TCP 22를 허용해도 OS 사용자와 맞는 SSH 키가 있어야 로그인할 수 있습니다. IAM이 EC2 조회를 허용하면 콘솔에서 상태를 볼 수 있지만, 다른 AWS API 작업은 그에 맞는 권한이 필요합니다. 최소 권한은 계정 침해나 운영 실수가 발생했을 때 접근 가능한 자원과 변경 범위를 줄입니다.” [시드니 실습 정책](../infra/lab-policy.json) · [AWS IAM 권한 거부 분석](https://docs.aws.amazon.com/IAM/latest/UserGuide/troubleshoot_access-denied.html)

### SSH 또는 DB 포트를 `0.0.0.0/0`에 열면 왜 위험하고 대안은 무엇인가?

“모든 IPv4에서 관리 서비스에 연결을 시도할 수 있어 자동 스캔, 인증 시도, 서비스 취약점에 노출되는 범위가 늘어납니다. SSH는 이번처럼 현재 관리 출발지의 `/32`와 공개 키 인증을 쓰거나, 관리 노드의 에이전트·IAM·네트워크 요건을 충족하면 Session Manager를 사용할 수 있습니다. DB는 프라이빗 서브넷에 두고, 필요한 DB 포트의 출발지를 애플리케이션 SG로 제한합니다.” [실제 SSH 규칙](evidence/sydney-inventory.txt) · [AWS Session Manager 전제 조건](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-prerequisites.html)

### 왜 가설 → 검증 순서를 유지했고 로그를 어떻게 활용했는가?

“한 번에 여러 값을 변경하면 어떤 조치가 원인을 해결했는지 알기 어렵습니다. 로컬 Nginx에서 홈은 200, 헬스체크만 404였습니다. 같은 주소와 포트로 두 요청이 access log에 들어갔기 때문에 포트 문제보다 파일 경로를 먼저 확인했습니다. error log에서 `html/health` 파일을 열 수 없다는 줄을 찾아 파일만 설치한 뒤, 같은 GET 요청을 반복하니 200과 `OK`가 나왔습니다.” 시드니에서 권한을 검증할 때도 호출자와 리전을 유지하고 VPC 생성 요청의 Project 태그만 바꿔 허용 여부를 비교했다. [로컬 재현 로그](evidence/local-nginx.txt) · [장애 분석 보고서](troubleshooting.md)

## 항목 4 · 발생 가능한 상황에 대한 답변

### 외부 접속에 실패하면 어떤 순서로 확인하는가?

| 순서 | 확인할 것 | 찾을 단서 |
|---|---|---|
| 1. 라우팅 | EC2가 속한 실제 서브넷과 그 경로표, `0.0.0.0/0 → IGW`, IGW의 VPC 연결 | 다른 서브넷 경로표를 보고 있거나 기본 경로의 대상이 맞지 않는지 확인한다. |
| 2. SG와 NACL | EC2에 붙은 SG에서 TCP 80과 테스트 출발지가 허용되는지 확인. 사용자 지정 NACL이 있으면 요청 포트와 응답 쪽 임시 포트도 확인 | 선언만 해 둔 SG와 실제 연결된 SG의 ID가 같은지 대조한다. |
| 3. 퍼블릭 IP와 DNS | EC2 콘솔의 현재 퍼블릭 IPv4, 요청 URL의 프로토콜·포트·경로, DNS A 레코드 또는 공개 호스트명 | IP로는 접속되고 이름으로 실패하면 DNS 해석 결과가 현재 주소로 이어지는지 확인한다. |
| 4. 프로세스와 로그 | `systemctl status nginx`, `ss -lntp`, `curl -i http://localhost/health`, 접근·오류 로그 | 404가 로그에 남으면 HTTP 요청은 도달했으므로 문서 루트와 라우트를 확인한다. 로컬은 200인데 같은 시각 외부 요청의 접근 로그가 없다면 앞 단계의 경로와 필터를 다시 대조한다. |

한 번에 한 설정을 조정하고, 같은 클라이언트·같은 URL·같은 HTTP 메서드로 다시 요청한다. 상태 코드와 시각을 기록하면 콘솔 정보와 로그를 맞출 수 있다. [장애 분석 보고서](troubleshooting.md)

### IAM 권한 부족은 어떻게 최소 범위로 해결하는가?

1. 브라우저의 역할 이름이나 `aws sts get-caller-identity`로 호출자를 확인한다. 오류 메시지에서 실패한 API, 리소스 ARN, 리전을 적는다.
2. 작업에 기존 리소스를 쓸 수 있는지 먼저 확인한다. 교육 환경에서는 기존 그룹의 사용 여부를 먼저 확인했다. 최종 실행에서는 작업 범위를 시드니와 프로젝트 태그로 제한한 전용 역할을 사용했다.
3. 새 권한이 업무에 필요한 경우에만 관리자에게 해당 **작업·리소스·조건**을 근거로 요청한다. 태그나 리전 조건이 충족되는지, 명시적 거부·권한 경계·조직 정책이 적용되는지도 확인한다.
4. 정책 시뮬레이터로 작업 범위를 시험하고, 지원되는 EC2 호출이면 `--dry-run`으로 실제 호출자의 권한을 확인한다. 시드니에서 Project 태그를 붙였을 때 관찰한 `DryRunOperation`은 권한 검사 통과다. 실제 인스턴스 실행과 웹 응답은 해당 리전에서 실행한 뒤 별도로 확인한다.

[실제 권한 오류와 해결](troubleshooting.md) · [AWS 액세스 거부 진단](https://docs.aws.amazon.com/IAM/latest/UserGuide/troubleshoot_access-denied.html) · [IAM 정책 시뮬레이터](https://docs.aws.amazon.com/IAM/latest/UserGuide/access_policies_testing-policies.html)

### 트래픽이 늘어 EC2를 두 대로 늘린다면 무엇을 바꾸는가?

현재는 단일 EC2가 모든 요청을 처리한다. 한 인스턴스의 CPU·네트워크나 Nginx 동시 요청 처리 한도에 닿을 수 있고, 그 인스턴스나 AZ에 장애가 나면 서비스가 중단된다. 이번 실습에서는 부하 시험을 하지 않았으므로 성능 병목은 측정 전 가설이다. 결정 전에 EC2의 CPU와 네트워크 지표, Nginx 응답 시간·오류율을 비교한다.

```mermaid
flowchart LR
    Client["외부 방문자"] --> ALB["Internet-facing ALB · 공개 서브넷 2개"]
    ALB --> Targets["Target Group · HTTP 80 · GET /health"]
    Targets --> A["AZ A · EC2 + Nginx"]
    Targets --> B["AZ B · EC2 + Nginx"]
```

- 같은 VPC의 서로 다른 두 AZ에 공개 서브넷을 두고 인터넷 공개 ALB의 리스너를 구성한다. 두 AZ에 웹 타깃을 하나씩 두고 동일한 배포본을 설치한다. ALB가 있는 AZ는 두 타깃의 AZ를 포함한다.
- 타깃 그룹은 HTTP 80으로 요청을 전달하고 `/health`의 200을 헬스체크에 쓴다. 방문자는 ALB의 DNS에 접속한다. 타깃 EC2는 프라이빗 서브넷에 둘 수 있으며, 타깃 SG의 TCP 80 출발지는 ALB SG로 제한한다.
- 고정 두 대를 자동 관리하려면 동일한 Launch Template과 두 AZ를 지정한 Auto Scaling Group을 추가할 수 있다. 두 타깃의 헬스 상태를 먼저 확인하고, 한 대의 헬스체크가 실패했을 때 다른 타깃이 계속 응답하는지 확인한다. 이 구성은 평가 문항의 확장 설계다.

[AWS ALB와 서브넷 요구사항](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/application-load-balancers.html) · [타깃 그룹과 헬스체크](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/load-balancer-target-groups.html) · [ALB 보안 그룹](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/load-balancer-update-security-groups.html)

### Billing에서 예상치 못한 비용이 보이면 무엇부터 확인하는가?

1. **Bills**에서 사용 날짜·서비스·리전을 본다. **Cost Explorer**에서 그 날짜 범위를 일별로 좁히고 서비스와 사용 유형을 묶어 어떤 줄이 늘었는지 확인한다. 팀 계정이라면 결제 계정과 실제 사용 계정도 맞춘다. 활성화한 비용 할당 태그가 있다면 프로젝트로 범위를 더 좁힌다.
2. 단일 웹 과제에서는 실행 중인 EC2, 중지했지만 남아 있는 EBS와 스냅샷, 자동 할당 퍼블릭 IPv4 또는 별도 EIP, 데이터 전송량부터 확인한다. 사용 유형이 NAT Gateway·ELB·RDS를 가리키면 그 서비스의 실제 목록과 리소스 ID를 본다.
3. 콘솔의 리전·이름·태그·ID로 이번 실습 자원인지 대조한다. EC2 종료 뒤 루트 EBS가 삭제됐는지 확인하고, 남은 실습 볼륨·스냅샷이나 별도 EIP가 있으면 보존 필요성을 확인한 뒤 정리한다. 네트워크 의존 자원이 모두 해제된 뒤 직접 만든 IGW와 VPC를 삭제한다.
4. 삭제 후 같은 리전에서 ID로 재조회하고 시각을 기록한다. Billing에는 이미 사용한 시간의 비용이 남을 수 있으므로 이후 사용량이 다시 늘어나는지 확인한다. 시드니에서는 종료 뒤 EC2·EBS·EIP와 네트워크 대상을 ID로 재조회해 보존했다.

[비용 그룹별 조회 방식](https://docs.aws.amazon.com/cost-management/latest/userguide/ce-table.html) · [AWS VPC 및 퍼블릭 IPv4 요금](https://aws.amazon.com/vpc/pricing/) · [이번 과제 정리 기록](cleanup-checklist.md)

## 항목 5 · 보너스 크레딧

**Docker 실행 보너스 요건을 증빙했다.** EC2에 Docker를 설치하고 공식 Nginx Alpine 이미지를 실행했다. 호스트 80번과 컨테이너 80번을 매핑했다. `docker ps`의 Up 상태, 내부 `localhost/` 200, 외부 `/health`의 200과 OK를 확인했다. HTTPS는 이번 제출에서 선택하지 않았다. [컨테이너 실행 화면](evidence/sydney-docker.jpg) · [외부 응답 화면](evidence/sydney-docker-health.jpg) · [실행 스크립트](../web/install-docker.sh)

## 평가 자리에서 보여 주는 순서

1. [아키텍처](architecture.png)와 [라우팅 기록](evidence/sydney-inventory.txt)을 열어 외부 요청의 IP, IGW, 퍼블릭 서브넷, EC2를 짚는다.
2. [외부 응답 화면](evidence/sydney-health.jpg)에서 B 방식, 시각, URL, 200과 `OK`를 확인한다. [SSH 기록](evidence/sydney-host.txt)과 [보안 그룹 기록](evidence/sydney-inventory.txt)으로 당시 서버 동작과 운영 출발지 제한을 확인한다.
3. [트러블슈팅 보고서](troubleshooting.md)에서 404와 IAM 거부 사례 중 하나를 가설·근거·조치 순서로 설명한다.
4. [정리 체크리스트](cleanup-checklist.md)를 열어 시드니의 EC2·EBS·EIP와 직접 만든 IGW·VPC의 정리 결과를 보여 준다.
