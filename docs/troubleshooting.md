# 장애 분석 보고서

## 시드니 최종 배포에서 리전과 요청 태그에 따른 권한 거부

| 단계 | 관찰과 조치 |
|---|---|
| 증상 | 같은 AWS Free 프로젝트의 소유자 세션에서 서울 `CreateVpc --dry-run`은 `UnauthorizedOperation`을 반환했다. 이후 시드니에서 제한 역할을 사용하니 프로젝트 태그 없는 VPC 생성 요청도 권한이 거부됐다. |
| 가설 | 서울 실패에는 AWS Settings 프로젝트의 배정 리전이 관련되어 있고, 시드니의 제한 역할은 생성 요청의 `Project` 태그를 조건으로 검사한다. |
| 검증 | 먼저 동일한 소유자 세션에서 리전만 바꿨다. 서울은 거부됐고, 프로젝트에 배정된 시드니에서는 `DryRunOperation`을 받았다. 이어 시드니의 동일한 제한 역할에서 `Project=sydney-peer-web`을 요청에 넣었을 때만 `DryRunOperation`이 반환됐다. S3 버킷 조회는 `AccessDenied`였다. |
| 조치 | 시드니를 명시하고 태그를 생성 요청에 포함했다. 역할에는 필요한 EC2 호출을 열거한 인라인 정책만 사용했다. |
| 결과 | 동일한 제한 역할로 시드니 VPC부터 EC2까지 생성했고, SSH와 내부 200, 아웃바운드 HTTPS 200, 외부 200/OK를 확인했다. |
| 재발 방지 | 계정의 프로젝트 배정 리전, 호출자의 역할 ARN, 생성 요청에 들어간 태그를 실제 시작 전에 확인한다. 리전과 태그는 한 번에 하나씩 바꿔 거부 조건을 확인한다. |

실제 권한 응답과 생성 결과는 서로 다른 기록을 대조한다. [IAM 검사 기록](evidence/sydney-iam.txt) · [시드니 인벤토리](evidence/sydney-inventory.txt) · [서버 내부 기록](evidence/sydney-host.txt) · [AWS 프로젝트 리전 규칙](https://docs.aws.amazon.com/accounts/latest/reference/project-regions.html)

## 오리건 실습에서 보안 그룹 생성이 거부된 사례

| 단계 | 실제 관찰과 조치 |
|---|---|
| 증상 | EC2 시작 과정이 **보안 그룹 생성** 단계에서 멈췄다. AWS는 실습 역할에 `ec2:CreateSecurityGroup`을 허용하는 자격 증명 기반 정책이 없다고 응답했다. |
| 가설 | 실습에서 허용한 범위는 기존 그룹 사용과 해당 그룹의 규칙 변경이다. |
| 검증 | 실패 로그에서 막힌 호출을 식별했다. 같은 VPC에서 실습이 제공한 `Web Server security group`을 찾고 기존 인바운드가 0개임을 확인했다. |
| 조치 | 그 그룹을 연결해 EC2를 시작했다. 그룹에 TCP 80은 전체 IPv4, TCP 22는 현재 PC의 공인 IPv4 한 개만 허용했다. |
| 결과 | 같은 인스턴스에서 포트 80 외부 요청이 **200 OK**를 반환했고 제한한 PC에서 SSH 접속에 성공했다. [보안 그룹 실측](evidence/oregon-security-group.txt) · [외부 curl 결과](evidence/external-health.txt) |
| 재발 방지 | 교육용 계정의 콘솔 작업은 실습 안내에서 허용한 VPC와 그룹을 먼저 확인한다. AWS 오류의 작업 이름과 로그에서 실패한 단계를 기록한다. |

## 오리건 실습에서 일반 인터넷 목적지 연결이 지연된 사례

| 단계 | 실제 관찰과 조치 |
|---|---|
| 증상 | EC2 첫 부팅 시 `localhost`의 홈은 200이었다. 이어 실행한 `example.com` HTTPS 요청은 타임아웃되어 `cloud-init status`에 오류가 표시됐다. |
| 가설 | 서버는 정상 기동했고, 보안 그룹의 아웃바운드 목적지 제한이 패키지 저장소와 일반 웹사이트 요청의 차이를 설명한다. |
| 검증 | SSH로 기본 경로와 `example.com` DNS 응답을 확인했다. `nginx -t`, 리스너, 서버 내부 HTTP, 외부 HTTP 모두 정상이었다. EC2 보안 탭의 아웃바운드는 AWS 접두사 목록과 엔드포인트의 TCP 443 항목으로 한정됐다. 같은 EC2에서 S3의 Amazon Linux 미러 목록에 요청하자 200이 반환됐다. |
| 조치 | 기존 실습 아웃바운드 범위에서 검증했다. 제출용 사용자 데이터는 설치와 로컬 검사까지만 수행하도록 수정했다. 외부 목적지는 SSH 검증 단계에서 따로 확인한다. |
| 결과 | SSH, 서버 내부 GET, 외부 GET과 AWS 패키지 HTTPS 200을 관찰했다. `example.com` 및 다른 일반 외부 주소의 성공은 확인하지 못했다. [SSH·아웃바운드 기록](evidence/ec2-ssh.txt) |
| 재발 방지 | 설치 종료 상태와 인터넷 경로 테스트를 따로 기록한다. 타임아웃 시 DNS, 호스트 기본 경로, SG의 목적지, 허용된 목적지와의 비교 결과를 남긴다. |

## 1. AWS가 IAM 정책 저장을 거부한 사례

2026년 11월 29일, 실습 사용자의 권한을 준비하는 과정에서 AWS 콘솔에서 직접 관찰했다.

| 단계 | 실제 관찰과 조치 |
|---|---|
| 증상 | 정책 편집기에서 문법 오류는 0개였지만 **정책 생성**을 누르면 AWS가 `The policy failed legacy parsing`을 반환했다. |
| 가설 | JSON 구문은 맞지만 ARN의 계정 번호 위치에 넣은 정책 변수 `${aws:PrincipalAccount}`가 해당 위치에서 허용되지 않는다고 보았다. |
| 검증 | 작업 목록·태그 조건·리전을 유지하고 `arn:aws:ec2:ap-northeast-2:<계정 자리>:vpc/*` 등에서 계정 자리만 실제 12자리 계정 ID로 바꿔 동일 이름으로 재시도했다. |
| 조치 | 계정 소유자의 숫자 ID로 ARN을 한정한 정책을 저장하고 실습 사용자에게 연결했다. 제출용 정책은 개인 계정 번호를 예시 값 `111122223333`으로 치환했다. |
| 결과 | 콘솔에 ‘정책 SeoulPeerWebLab이(가) 생성되었습니다’가 표시됐다. 이후 `peer-web-student`의 단기 세션으로 서울에서 EC2 AMI와 인스턴스 유형 조회가 성공했다. |
| 재발 방지 | README의 최초 설정 단계에서 예시 번호를 모두 치환하도록 안내한다. 편집기 문법 검사, 서비스의 정책 저장 성공, 실습 사용자로 실제 API 호출을 각각 확인한다. |

## 2. 홈은 열리는데 상태 확인은 404

**관찰한 범위**는 Windows에서 실행한 Nginx 1.31.10의 루프백 연결이다. 배포 폴더의 `index.html`과 `nginx.conf`를 사용했다. Windows 실행을 위해 사용자 지시문을 제외하고 경로, 작업 프로세스 수, 수신 주소를 바꿨다. 요청 경로와 파일 매핑 규칙은 배포본과 같다. AWS 네트워크를 통과하는 검증은 README의 외부 증빙 항목에서 다룬다. [실측 요청과 로그](evidence/local-nginx.txt)

| 단계 | 관찰과 판단 |
|---|---|
| 증상 | 첫 배포에서 홈 파일만 복사한 상황을 재현했다. 같은 프로세스에 `GET /`를 보내면 200, `GET /health`를 보내면 404였다. |
| 가설 | ① 서버가 내려갔다. ② 요청이 다른 서버 블록에 도달했다. ③ 현재 블록의 문서 루트에 `health` 파일이 빠졌다. |
| 검증 | 같은 포트에서 홈 내용이 배포본과 바이트 단위로 일치해 ①의 가능성이 낮아졌다. 접근 로그에 두 요청이 모두 찍혔다. 오류 로그에는 매칭된 서버 `_`와 실제로 열려고 한 파일 `<fixture>/html/health`가 남았다. 해당 디렉터리에는 `index.html`만 있었다. |
| 조치 | 배포본 `web/health`를 같은 문서 루트에 복사했다. 동작 중인 서버 설정과 네트워크 설정은 그대로 두고 파일 하나만 복구했다. |
| 결과 | 동일 주소에 다시 요청해 `200 OK`, `text/plain; charset=utf-8`, 본문 `OK`와 줄바꿈(3바이트)을 관찰했다. 접근 로그에도 상태 코드가 404 → 200으로 바뀌었다. |
| 재발 방지 | `web/install.sh`가 두 파일을 함께 설치하고 배포 전 `health` 내용이 `OK`인지 검사한다. 검수자는 서버 내부와 외부에서 각각 `/health`의 상태 코드와 본문을 모두 확인한다. |

### AWS 배포에서 같은 문제를 확인하는 방법

아래 명령은 SSH로 접속한 EC2에서 실행한다. 실제 장애가 있으면 먼저 실패 시각·명령·로그를 보관한다. 다른 사람이 사용하는 서버에서는 정상 파일을 옮겨 장애를 만들 필요가 없다.

```bash
date -Is
curl -sS -o /dev/null -w 'root=%{http_code}\n' http://localhost/
curl -sS -i http://localhost/health
sudo nginx -t
sudo nginx -T 2>&1 | grep -E 'listen |root |location = /health'
ls -l /usr/share/nginx/html/index.html /usr/share/nginx/html/health
sudo tail -n 12 /var/log/nginx/access.log
sudo tail -n 12 /var/log/nginx/error.log
```

누락이 확인되면 홈 디렉터리에 업로드한 원본과 설치 경로를 비교하고 복구한다.

```bash
sudo install -m 0644 ~/web/health /usr/share/nginx/html/health
curl -i http://localhost/health
```

### 다른 증상이 나오면

| 관찰 | 다음 검증 | 조치 기준 |
|---|---|---|
| 로컬은 200, 외부는 타임아웃 | 현재 퍼블릭 IPv4, 서브넷이 실제 사용하는 경로표, IGW 연결, EC2에 연결된 SG, `ss -lnt` 순으로 확인 | 일치하지 않는 설정 한 개를 바로잡은 뒤 같은 PC에서 재요청한다. 접근 로그에 동시에 새 요청이 생기는지 대조한다. |
| 연결 거부 | `systemctl status nginx`, `sudo ss -lntp`, `sudo journalctl -u nginx -n 30` | 서비스 기동 실패, 80 포트 충돌, `127.0.0.1` 전용 수신 여부를 구별한다. |
| SSH 타임아웃 / 공개 키 거부 | 첫 경우에는 현재 출구 IP와 22 소스를 비교한다. `Permission denied (publickey)`이면 `ec2-user`, EC2 키페어 이름, 실제 `-i` 경로를 확인한다. | IP 변경 시 기존 실습 규칙만 현재 `/32`로 교체한다. 키 오류는 올바른 사용자와 개인 키로 재접속한다. |
| AWS API에서 `UnauthorizedOperation` | `aws sts get-caller-identity`, 호출 리전, 실패한 API 이름, 리소스에 붙은 Project 태그, 생성 시 요청 태그를 확인한다. | 누락된 전제 조건이나 해당 작업의 좁은 권한을 고친다. 실습 역할에 관리자 권한을 붙이면 원인을 검증할 수 없다. |
