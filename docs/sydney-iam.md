# 시드니 EC2 실습에서 IAM 권한을 사용한 방법

실제 권한은 **IAM 설정**, **AWS 인프라 작업**, **EC2 운영체제 작업**에 맞춰 나눴다. 기존 프로젝트 소유자 역할이 배포 역할을 준비하고, 배포 역할의 임시 자격 증명으로 AWS 리소스를 만들었다. EC2 안에서 패키지를 설치하거나 설정 파일을 수정할 때는 SSH 사용자와 `sudo`를 사용했다. [실행 절차](sydney-run.md) · [최초 제출 IAM 확인 로그](evidence/sydney-iam.txt)

```text
AccountFullAccessRole  →  실습 역할 생성 · 신뢰 관계 설정 · 정책 연결
          ↓ sts:AssumeRole
PeerSydneyWebLab / PeerSydneyWebDemo  →  AWS API로 네트워크 · EC2 작업
          ↓ EC2가 시작된 뒤 SSH 키로 별도 접속
ec2-user + sudo  →  EC2 안에서 Nginx · Docker · Certbot 설치와 설정
```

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

## 3. 인라인 정책 하나 안에서 작업별로 나눈 권한

최초 제출 역할에는 `Ec2PeerWebLab`, 시연 역할에는 `Ec2PeerWebDemo` 인라인 정책을 각각 하나씩 연결했다. 배포 작업의 조회·생성·연결·정리는 같은 배포 역할이 수행하고, 정책 속 여러 `Statement`가 작업과 자원, 조건을 나눠 제어하는 구조였다. 아래 표는 저장소에 보존한 최초 제출 정책의 실제 규칙이다. [최초 제출 정책 JSON](../infra/lab-policy.json)

| 배포 단계 | 대표 규칙과 API | 권한 범위 |
|---|---|---|
| 시작 전 조회 | `ReadLabInventoryInSydney` · `ec2:DescribeVpcs`, `ec2:DescribeInstances` 등 | 조회 작업을 항목별로 열거했다. 이 규칙은 `Resource: "*"`를 사용하고 `aws:RequestedRegion`으로 시드니만 허용한다. |
| 네트워크 생성 | `CreateTaggedLabResources`, `UseLabVpcForChildren` · `ec2:CreateVpc`, `ec2:CreateSubnet`, `ec2:CreateSecurityGroup` 등 | 신규 자원은 생성 요청에 `Project=sydney-peer-web` 태그가 필요하다. 기존 VPC 아래에 서브넷이나 보안 그룹 등을 만들 때는 그 VPC에도 실습 태그가 있어야 한다. |
| 연결과 인바운드 | `ConnectAndRemoveLabResources`, `TagIngressRuleAtCreation` · `ec2:AttachInternetGateway`, `ec2:CreateRoute`, `ec2:AuthorizeSecurityGroupIngress` 등 | 연결하거나 변경할 기존 자원은 시드니의 태그가 붙은 실습 자원으로 제한했다. 새 인바운드 규칙에도 실습 태그 조건을 뒀다. |
| EC2 시작 | `LaunchAmazonOwnedImage`, `UseLabNetworkAndKey`, `LaunchOnePermittedType`, `CreateTaggedNetworkInterface`, `UseSmallEncryptedRoot` · `ec2:RunInstances` | Amazon 소유 AMI와 실습 태그가 있는 기존 서브넷·보안 그룹·키 페어를 사용한다. 새 인스턴스는 `t3.micro`와 IMDSv2 필수, 볼륨은 암호화된 8 GiB `gp3`로 조건을 뒀다. |
| 최초 배포 정리 | `ConnectAndRemoveLabResources` · `ec2:TerminateInstances`, `ec2:DeleteVolume`, `ec2:DeleteVpc` 등 | 태그가 붙은 시드니 실습 자원을 같은 배포 역할로 정리했다. 배포 역할 자체의 인라인 정책과 역할 삭제는 소유자 세션에서 진행했다. |

`aws:RequestTag/Project`는 **지금 보내는 생성 요청에 들어 있는 태그**, `ec2:ResourceTag/Project`는 **이미 존재하는 자원에 붙어 있는 태그**를 검사한다. 최초 제출에서 `TagDuringCreationOnly`는 새 리소스를 만드는 API와 함께 들어온 `ec2:CreateTags`를 허용했다. [최초 제출 정책 JSON](../infra/lab-policy.json)

### 허용과 거부를 실제로 시험한 결과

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

**정책이 하나인 이유를 물으면**  “한 번의 실습에서 같은 작업자가 네트워크와 EC2를 배포하고 정리했습니다. 그래서 배포 역할에는 인라인 정책 하나를 붙이고, 그 안에서 조회, 생성, 연결, EC2 시작, 정리의 규칙을 나눴습니다. 예를 들어 조회는 시드니로 제한했고, 기존 실습 자원 수정에는 프로젝트 태그를 요구했습니다.”
