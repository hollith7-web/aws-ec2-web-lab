# 시드니 직접 구축 재현 절차

## 1. 사용할 계정과 리전 확인

AWS Settings의 프로젝트 정보에서 리전이 `ap-southeast-2`인지 확인하고 프로젝트의 AWS Console을 연다. 비용 및 사용량 위젯에서 Free 플랜과 남은 크레딧을 확인한다. 이 실행의 시작 시 잔액은 US$100이었다. EC2와 연결 자원은 Free 플랜에서 사용량이 크레딧에 반영되며, 사용 후에는 종료·삭제 절차를 실행한다. 이번 계정의 기본 리전은 시드니였고 과제 작성자의 요청에 따라 서울 대신 사용했다. [AWS Free 플랜](https://docs.aws.amazon.com/awsaccountbilling/latest/aboutv2/free-tier-plans.html) · [프로젝트 리전](https://docs.aws.amazon.com/accounts/latest/reference/project-regions.html)

## 2. 배포 전용 IAM 역할 준비

프로젝트의 기존 소유자 세션은 역할 준비와 최종 역할 정리에만 사용한다. EC2와 VPC 작업은 **`PeerSydneyWebLab`** 역할로 실행한다. 프로젝트 계정에는 AWS Builder ID 소유자 세션을 통해 접속했다.

CloudShell 또는 승인된 AWS CLI 환경의 저장소 루트에서 아래 예를 실행한다. CloudShell을 쓰는 경우 저장소를 가져오고 SSH **공개 키만** CloudShell로 복사한다. `aws sts get-caller-identity`의 계정이 의도한 프로젝트와 일치하는지 먼저 확인한다.

```bash
export AWS_REGION=ap-southeast-2 AWS_DEFAULT_REGION=ap-southeast-2 AWS_PAGER=""
account=$(aws sts get-caller-identity --query Account --output text)
owner_role=$(aws iam get-role --role-name AccountFullAccessRole --query Role.Arn --output text)
umask 077
mkdir -p ../peer-sydney-private
sed "s/111122223333/${account}/g" infra/lab-policy.json > ../peer-sydney-private/policy.json
jq -n --arg role "$owner_role" \
  '{Version:"2012-10-17",Statement:[{Effect:"Allow",Principal:{AWS:$role},Action:"sts:AssumeRole"}]}' \
  > ../peer-sydney-private/trust.json
aws iam create-role --role-name PeerSydneyWebLab \
  --assume-role-policy-document file://../peer-sydney-private/trust.json
aws iam put-role-policy --role-name PeerSydneyWebLab --policy-name Ec2PeerWebLab \
  --policy-document file://../peer-sydney-private/policy.json
```

역할에는 EC2·VPC 구성과 확인·정리에 필요한 정책 한 개를 연결한다. 요청·리소스의 `Project=sydney-peer-web` 태그, 리전, `t3.micro`, 암호화한 8 GiB gp3, IMDSv2 조건을 적용한다. 실제 검사에서 태그가 있는 VPC 생성은 `DryRunOperation`, 태그가 빠진 요청은 `UnauthorizedOperation`, S3 버킷 목록 요청은 `AccessDenied`였다. [정책 템플릿](../infra/lab-policy.json) · [IAM 실측](evidence/sydney-iam.txt)

## 3. VPC와 EC2 직접 생성

### 실습 PC에서 공개 키 준비

```bash
mkdir -p ../peer-sydney-private
ssh-keygen -t ed25519 -f ../peer-sydney-private/sydney-key
curl -4fsS https://checkip.amazonaws.com
```

기존 파일이 있는 경우 다른 이름을 쓴다. 마지막 명령의 IPv4 뒤에 `/32`를 붙여 배포 입력에 사용한다. VPN을 사용한다면 SSH 접속 시에도 같은 출구 주소를 쓴다.

### 제한 역할이 적용된 셸에서 실행

```bash
(
  session=$(aws sts assume-role --role-arn "arn:aws:iam::${account}:role/PeerSydneyWebLab" \
    --role-session-name peer-web --duration-seconds 3600 \
    --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text)
  read -r AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN <<< "$session"
  export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
  unset session
  aws sts get-caller-identity --query Arn --output text
  bash infra/provision.sh 내_공인_IPv4/32 ../peer-sydney-private/sydney-key.pub ../peer-sydney-private/run
)
```

스크립트가 보여 주는 계정, 리전, SSH 출발지, AMI와 유형을 확인하고 `CREATE`를 입력한다. 전용 VPC `10.81.0.0/16`과 퍼블릭 서브넷 `10.81.1.0/24`를 만들고, IGW와 사용자 지정 경로표를 연결한다. 새 SG는 HTTP 80 전체 IPv4, SSH 22 현재 IP 한 개만 허용한다. Amazon Linux 2023 x86_64의 적격 AMI에 `t3.micro` 한 대, 암호화한 8 GiB gp3, CPU 크레딧 `standard`, IMDSv2를 사용한다. 별도 Elastic IP를 할당하지 않는다. 각 결과는 지정한 디렉터리의 `state.env`에 순차 기록한다. [배포 스크립트](../infra/provision.sh) · [실제 인벤토리](evidence/sydney-inventory.txt)

## 4. SSH, Nginx, 외부 응답과 Docker

EC2 콘솔에서 인스턴스의 시스템 로그를 열고 ED25519 호스트 공개 키 지문을 SSH 연결 화면과 대조한다. Git Bash에서 현재 퍼블릭 IP와 개인 키 경로를 지정하고 수행한다.

```bash
KEY=../peer-sydney-private/sydney-key
PUBLIC_IP=검증할_EC2_퍼블릭_IPv4
scp -i "$KEY" -r web "ec2-user@$PUBLIC_IP:~/"
ssh -i "$KEY" "ec2-user@$PUBLIC_IP" 'sudo bash ~/web/install.sh'
ssh -i "$KEY" "ec2-user@$PUBLIC_IP" 'id -un; systemctl is-active nginx; curl -i http://localhost/; curl -4fsS -o /dev/null -w "%{http_code}\\n" https://example.com/'
bash scripts/verify-external.sh "$PUBLIC_IP"
```

처음에는 호스트 Nginx 서비스를 실행해 필수 검증을 마쳤다. Docker 보너스도 같은 EC2에서 수행했다. `web/install-docker.sh`는 Docker를 설치하고 공식 Nginx Alpine 이미지를 가져온 뒤 해시가 붙은 주소를 사용한다. 기존 호스트 서비스와 포트가 겹치므로 설정 검사를 마친 뒤 호스트 Nginx를 중지하고 컨테이너를 띄운다. 호스트 TCP 80 → 컨테이너 TCP 80이다. [NGINX 공식 이미지](https://gallery.ecr.aws/nginx/nginx) · [Docker 실행 스크립트](../web/install-docker.sh)

```bash
ssh -i "$KEY" "ec2-user@$PUBLIC_IP" 'sudo bash ~/web/install-docker.sh; sudo docker ps; curl -i http://localhost/'
bash scripts/verify-external.sh "$PUBLIC_IP"
```

Docker 내부와 외부 검증은 서로 다른 위치에서 실행한다. [실제 컨테이너 이미지 해시·포트·내부 응답](evidence/sydney-docker.txt) · [외부 응답](evidence/sydney-docker-external.txt)

## 5. 리소스 정리

검증 후 `state.env`의 리전·VPC·EC2 ID가 이번 실행에 해당하는지 검토한다. 같은 배포 역할로 EC2를 종료하고 EBS·EIP 상태를 조회한다. 이후 SG와 경로표 연결, 경로표, 서브넷, IGW 연결과 IGW, VPC, 키페어 순으로 정리한다. 마지막에는 프로젝트 소유자 세션으로 임시 역할의 인라인 정책과 역할을 삭제한다. 리소스 조회로 삭제 결과를 확인하고 Billing은 이후 반영된 사용량을 확인하는 데 쓴다. [정리 명령과 실측](cleanup-checklist.md)
