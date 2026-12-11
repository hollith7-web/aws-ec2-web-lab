# 시드니 EC2 실습에서 IAM 권한을 사용한 방법

프로젝트 소유자 역할로 배포 전용 역할을 준비하고, 필요한 AWS 리소스 작업은 그 배포 역할을 맡아서 수행했다. 웹 서버 설치와 인증서 설정은 SSH로 EC2에 접속해 리눅스에서 수행했다. 최초 제출과 별도 시연에는 각각의 배포 역할을 사용했다. [실행 절차](sydney-run.md) · [최초 제출 IAM 확인 로그](evidence/sydney-iam.txt)

## 1. 실제 작업과 사용한 권한

| 작업 | 사용한 역할 또는 권한 | 확인할 내용 |
|---|---|---|
| 최초 배포용 역할 이름·신뢰 관계 설정, 인라인 정책 추가 | 기존 프로젝트 소유자 역할 `AccountFullAccessRole` | `iam get-role`, `iam create-role`, `iam put-role-policy`를 사용했다. |
| 최초 제출용 VPC·서브넷·인터넷 게이트웨이·라우팅·보안 그룹·EC2 구성 | 제한 역할 `PeerSydneyWebLab`과 인라인 정책 `Ec2PeerWebLab` | `sts:AssumeRole`로 임시 세션을 얻고, `get-caller-identity`로 역할을 확인한 뒤 배포했다. |
| 별도 시드니 시연 네트워크와 EC2 생성, 12월 11일 시연 EC2 재배포 | 제한 역할 `PeerSydneyWebDemo`와 인라인 정책 `Ec2PeerWebDemo` | 12월 11일에는 CloudShell에서 `assumed-role/PeerSydneyWebDemo/peer-review-dec11`을 확인한 뒤 `ec2:RunInstances`로 기존 시연 네트워크에 새 EC2를 시작했다. |
| 11월 29일 시연 보안 그룹의 HTTPS 443 인바운드 추가 | 로그인된 AWS 콘솔 세션 | 보안 그룹에서 규칙 저장과 적용 결과를 확인했다. 해당 API 호출의 정확한 IAM 역할은 감사 로그에서 확인하지 못했다. |
| Nginx·Docker·Certbot 설치와 Nginx 인증서 설정 | SSH 사용자 `ec2-user`의 리눅스 `sudo` | SSH 키로 접속하고 서버 내부에서 패키지를 설치하거나 설정 파일을 적용했다. |
| 최초 제출 리소스 정리 | 제한 역할 `PeerSydneyWebLab` | EC2 종료와 VPC 연결 자원 삭제를 수행했다. |
| 최초 제출용 인라인 정책과 역할 삭제 | 기존 프로젝트 소유자 세션 | 배포용 역할은 AWS 자원 정리 뒤 삭제했다. |

## 2. 신뢰 관계와 권한 정책을 설정한 순서

1. **신뢰 관계**를 설정했다. 시연 역할 `PeerSydneyWebDemo`의 `Principal`은 현재 프로젝트의 `role/managed/AccountFullAccessRole`을 가리킨다. `Action`은 `sts:AssumeRole`이다. 이 정책은 해당 소유자 역할의 세션이 시연 역할을 맡을 수 있게 한다. 최초 제출 역할도 같은 방식으로 준비했다.
2. **권한 정책**을 배포 역할에 붙였다. 신뢰 관계에서 맡을 수 있게 한 역할이 실제로 수행할 AWS API와 조건을 여기에서 정한다. 콘솔의 권한 탭에 표시되는 **인라인 정책**은 해당 역할에 직접 저장된 정책이다.
3. CloudShell에서 `aws sts assume-role`을 호출해 임시 자격 증명을 받았다. 그 자격 증명을 배포 명령을 실행하는 셸에 적용하고 `aws sts get-caller-identity --query Arn --output text`로 실제 호출 주체를 확인했다. 최초 제출의 확인 값은 `assumed-role/PeerSydneyWebLab/peer-web`이었다. 구체적인 재현 명령은 실행 절차에 있다. [최초 역할 준비](sydney-run.md#2-배포-전용-iam-역할-준비) · [배포 역할 세션 적용](sydney-run.md#제한-역할이-적용된-셸에서-실행)

## 3. 최소 권한을 적용하고 검증한 방법

최초 제출 정책에서는 EC2 조회 작업을 항목별로 열거하고 `aws:RequestedRegion`을 시드니로 제한했다. `Describe…` 목록 조회에는 `Resource: "*"`가 쓰였고, 생성·연결·삭제는 시드니의 자원 종류와 프로젝트 태그로 범위를 좁혔다. 생성 요청에는 `aws:RequestTag/Project=sydney-peer-web`, 기존 자원 조작에는 `ec2:ResourceTag/Project=sydney-peer-web` 조건이 적용됐다. EC2 시작에는 Amazon 소유 AMI, `t3.micro`, IMDSv2 필수, 암호화된 8 GiB `gp3` 볼륨 조건을 사용했다. [최초 제출 정책 JSON](../infra/lab-policy.json)

| 최초 제출에서 확인한 요청 | 결과 | 의미 |
|---|---|---|
| 제한 역할로 시드니 VPC 생성 권한 검사, `Project` 태그 포함 | `DryRunOperation` | 실제 VPC를 만들지 않는 권한 검사에 통과했다. |
| 같은 역할과 리전에서 `Project` 태그를 빼고 다시 검사 | `UnauthorizedOperation` | 필요한 태그 조건이 빠진 요청은 거부됐다. |
| 같은 역할로 S3 버킷 목록 조회 | `AccessDenied` | 실습에 필요하지 않은 S3 목록 작업은 허용되지 않았다. |

최초 제출 역할에는 관리형 정책 연결 목록이 비어 있었고 `Ec2PeerWebLab` 인라인 정책이 확인됐다. 서울 VPC 생성 권한 검사는 기존 `AccountFullAccessRole`로도 AWS Organizations의 서비스 제어 정책(SCP)에서 명시적으로 거부됐다. 계정에 적용된 SCP의 명시적 거부는 IAM 역할의 허용보다 우선한다. [허용·거부 기록](evidence/sydney-iam.txt)

## 4. 콘솔에서 보여 줄 곳

1. **IAM → 역할 → `PeerSydneyWebDemo` → 신뢰 관계**에서 `AccountFullAccessRole`과 `sts:AssumeRole`을 가리킨다. “누가 이 역할을 맡을 수 있나?”에 대한 화면이다.
2. **권한 → `Ec2PeerWebDemo` 왼쪽 화살표**에서 정책 미리 보기를 펼친다. `ap-southeast-2`, `Project=sydney-peer-web`, `t3.micro`를 가리킨다. “맡은 역할로 어떤 AWS 작업을 할 수 있나?”에 대한 화면이다.
3. **EC2 → 인스턴스 세부 정보 → IAM 역할**이 비어 있으면, 화면의 IAM 역할 항목은 EC2가 자체적으로 AWS API에 접근할 때 사용하는 인스턴스 역할이라고 설명한다. 이번 배포 역할은 작업자가 CloudShell에서 사용했고, EC2의 Nginx는 정적 파일을 제공했다.
4. **보안 그룹과 SSH**를 물으면 변경 권한과 통신 결과를 순서대로 설명한다. IAM은 보안 그룹을 수정할 수 있는지를, 보안 그룹은 출발지에서 EC2의 TCP 22번으로 들어올 수 있는지를, EC2의 SSH 서버는 `ec2-user`와 키로 로그인할 수 있는지를 각각 확인한다.

**평가 때 말하기**  “기존 프로젝트 소유자 역할로 배포 전용 역할과 인라인 정책을 준비했습니다. 실제 AWS 배포는 STS 임시 자격 증명으로 제한된 역할을 맡아 실행했습니다. 태그가 있는 VPC 생성 권한 검사는 통과했고, 태그를 빼거나 S3 목록을 요청하면 거부됐습니다.”
