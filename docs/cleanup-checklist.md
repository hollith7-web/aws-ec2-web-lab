# 실습 리소스 정리 기록

## 시드니 최종 실행

2026년 11월 29일 시드니(`ap-southeast-2`) 프로젝트에서 직접 만든 리소스다. 외부 접속과 Docker 검증 결과를 보존한 뒤 동일한 배포 역할로 종료·삭제하고, 리소스 ID 필터로 다시 조회했다. [삭제 전 AWS 조회](evidence/sydney-inventory.txt) · [종료·삭제 결과](evidence/sydney-cleanup.txt)

| 과제 확인 항목 | 실제 대상과 확인 결과 |
|---|---|
| EC2 | `i-0e26dfd8570b69b50` 상태 `terminated` |
| 루트 EBS | `vol-057d6de81bb9034c0` ID 조회 `[]`. 암호화 8 GiB gp3, 시작 시 종료 시 삭제 설정 |
| EIP | 외부 검증 주소 `13.211.222.23`의 Elastic IP 조회 `[]`. 실행에서 사용한 주소는 자동 할당 퍼블릭 IPv4 |
| IGW | `igw-0b47c63ab6d823e1b` 분리·삭제 후 ID 조회 `[]` |
| VPC | `vpc-024323ab1a74ec140` 삭제 후 ID 조회 `[]` |
| 네트워크·키페어 | 실습 서브넷·경로표·SG·키페어 ID 또는 이름 조회 `[]`. 생성하지 않은 NAT Gateway는 실습 VPC 필터의 결과가 `[]` |
| IAM | 배포용 `PeerSydneyWebLab`의 인라인 정책을 지우고 역할을 삭제한 뒤 역할 조회 오류 `NoSuchEntity` 확인 |

EC2, EBS, 퍼블릭 IPv4는 Free 플랜에서 사용 가능한 자원으로 골랐다. 시작 전 잔액은 US$100이었다. 지연 반영되는 최종 크레딧 차감액은 자원 삭제 조회로 확정할 수 없다. [계정과 역할 사전 검증](evidence/sydney-iam.txt) · [AWS Free 플랜 안내](https://docs.aws.amazon.com/awsaccountbilling/latest/aboutv2/free-tier-plans.html)

## 오리건 실제 배포

2026년 11월 29일 17:37~17:39 KST에 AWS Skill Builder 임시 계정의 자원을 정리했다. 인스턴스 종료 전 볼륨 ID와 **종료 시 삭제** 설정을 기록한 뒤 인스턴스를 종료하고 해당 ID로 조회했다. [삭제 전 EBS](evidence/oregon-storage.txt) · [종료·삭제 후 콘솔 기록](evidence/oregon-cleanup.txt)

| 대상 | 확인 결과 |
|---|---|
| EC2 `i-044f2c89a6c24358c` | 인스턴스 상태 **종료됨** |
| EBS `vol-03c2b3c548455dae3` | 콘솔의 해당 볼륨 ID 필터에서 **일치하는 볼륨을 찾을 수 없음** |
| 퍼블릭 IPv4 및 Elastic IP | 자동 할당 IPv4는 EC2 종료로 반납. 오리건 콘솔에서 별도 할당된 탄력적 IP 없음 |
| IGW·VPC·서브넷·경로표·보안 그룹 | AWS Builder Labs 제공 자원. 임시 실습을 종료했고, **Start Lab**으로 돌아가 콘솔 열기 버튼이 사라진 것을 확인. AWS의 개별 ID 삭제 결과는 세션 종료 후 조회하지 못했다. |
| NAT Gateway·로드 밸런서·RDS·EC2 키페어 | 이 배포에서 별도 생성하지 않음. SSH 공개 키를 인스턴스 부팅 시 OS 사용자에 등록 |
| 과금 | AWS가 제공한 무료 임시 실습 계정에서 실행. 개인 AWS 계정의 유료 플랜 전환이나 유료 구독 신청 없이 진행 |

종료 전 검증한 URL은 README에서 증빙용으로 확인할 수 있다. 무료 교육 실습의 자원을 처음부터 직접 만든 것으로 평가하지 않도록, 아래에 서울 계정의 직접 생성·삭제 기록도 남겼다.

### 1. 서울 실습 정리 결과

2026년 11월 29일 16:59 KST에 실습 전용 자원을 정리했다. 삭제 전 VPC에 EC2와 ENI가 없는지 확인하고 각 자원의 Project·Name 태그를 이번 실행 ID와 대조했다. 삭제 후 같은 서울 리전에서 ID 또는 키 이름으로 다시 조회했다. 다른 계정에서 진행하는 교육 실습은 별도로 기록한다. [생성 당시 네트워크](evidence/aws-network.json) · [EC2 시작 전 목록](evidence/pre-launch.json) · [삭제 시각과 최종 조회 결과](evidence/seoul-cleanup.json)

| 자원 | 실제 대상 | 결과 |
|---|---|---|
| EC2 / EBS | 실습 VPC / 해당 Project 태그 | EC2 시작 요청은 dry-run까지만 실행. 인스턴스 0대, 태그 볼륨 0개 |
| 퍼블릭 IPv4 / Elastic IP | 인스턴스 자동 할당 / 별도 할당 | 인스턴스 미생성으로 자동 IPv4 미할당. EIP 할당 호출 없음, 태그 EIP 0개 |
| NAT Gateway / ELB·ALB / RDS | 서울 실습 범위 | NAT 조회 0개. 로드 밸런서와 DB 생성 작업 없음 |
| ENI / 보안 그룹 | 해당 VPC / `sg-07d1a2f06f365439a` | ENI 0개 확인 후 SG 삭제. ID 조회 0개 |
| 사용자 지정 경로표 | `rtb-0f2ed86688e482952` | 서브넷 명시적 연결을 해제하고 삭제. ID 조회 0개 |
| 서브넷 | `subnet-044d4a4e33f657ec8` | 삭제. ID 조회 0개 |
| Internet Gateway | `igw-081399732fdca95cd` | VPC 분리 후 삭제. ID 조회 0개 |
| VPC | `vpc-0fb5fe53fe46ffd35` | 삭제. ID 조회 0개 |
| EC2 키페어 | `key-04eab760b08b3a0c2` | 등록된 키 삭제. 이름 조회 0개. 개인 키는 제출물에서 제외 |
| 계정 단위 IAM / Billing | `peer-web-student`, `SeoulPeerWebLab` | 과제용 사용자와 정책은 보존. 이 표는 실습 자원 조회 결과이며 최종 청구액은 별도 확인 대상 |

### 2. 실행 순서

아래는 로컬 Git Bash에서 실행하는 **삭제 명령**이다. 본인이 생성한 상태 파일을 읽고 계정·리전·대상 ID와 증빙 보관 여부를 먼저 확인한다. 각 블록에서 오류가 발생하면 다음 블록으로 넘어가기 전에 해당 자원의 실제 상태를 확인한다.

```bash
source ../peer-lab-private/run/state.env
export AWS_REGION="$REGION" AWS_PAGER=""
aws sts get-caller-identity --query Arn
printf 'Region=%s  Instance=%s  VPC=%s  RootVolume=%s\n' "$REGION" "$INSTANCE_ID" "$VPC_ID" "$VOLUME_ID"
aws ec2 describe-instances --instance-ids "$INSTANCE_ID" \
  --query 'Reservations[].Instances[].[InstanceId,VpcId,Tags,BlockDeviceMappings]'
```

1. EC2를 종료한다. `stopped` 상태에서는 EBS가 남는다. 종료된 인스턴스가 잠시 목록에 보이는 것은 정상이다.

```bash
aws ec2 terminate-instances --instance-ids "$INSTANCE_ID"
aws ec2 wait instance-terminated --instance-ids "$INSTANCE_ID"
aws ec2 describe-instances --instance-ids "$INSTANCE_ID" --query 'Reservations[].Instances[].[InstanceId,State.Name]'
aws ec2 describe-volumes --filters "Name=volume-id,Values=$VOLUME_ID" --query 'Volumes[].[VolumeId,State]'
aws ec2 describe-volumes --filters Name=tag:Project,Values=sydney-peer-web --query 'Volumes[].[VolumeId,State]'
```

2. 루트 볼륨 삭제는 비동기다. 위 조회에서 잠시 보이면 다시 확인한다. 직접 추가한 실습 볼륨만 `available`·ID·태그를 확인한 뒤 `aws ec2 delete-volume --volume-id 실제vol-ID`로 정리한다. 선택 서비스가 있으면 해당 리소스와 ENI가 먼저 사라져야 VPC를 지울 수 있다. EIP 연결 해제만 하면 할당은 남는다. 기본 스크립트에는 EIP 할당 요청이 없다.

3. 사용자 지정 네트워크와 키페어를 정리한다. 다음 명령은 외부 요청의 경로도 함께 제거한다.

```bash
aws ec2 describe-network-interfaces --filters "Name=vpc-id,Values=$VPC_ID" --query 'NetworkInterfaces[].[NetworkInterfaceId,Status,Description]'
aws ec2 delete-security-group --group-id "$SG_ID"
aws ec2 disassociate-route-table --association-id "$ASSOC_ID"
aws ec2 delete-route-table --route-table-id "$RT_ID"
aws ec2 delete-subnet --subnet-id "$SUBNET_ID"
aws ec2 detach-internet-gateway --internet-gateway-id "$IGW_ID" --vpc-id "$VPC_ID"
aws ec2 delete-internet-gateway --internet-gateway-id "$IGW_ID"
aws ec2 delete-vpc --vpc-id "$VPC_ID"
aws ec2 delete-key-pair --key-name "$KEY_NAME"
```

4. 마지막에 실행한 리전에서 다시 조회한다. 삭제된 자원은 필터 조회에서 `[]`가 된다. 권한 오류나 리전 오류는 삭제 증거로 기록할 수 없다.

```bash
date -Is
aws ec2 describe-vpcs --filters "Name=vpc-id,Values=$VPC_ID" --query 'Vpcs[].VpcId'
aws ec2 describe-internet-gateways --filters "Name=internet-gateway-id,Values=$IGW_ID" --query 'InternetGateways[].InternetGatewayId'
aws ec2 describe-subnets --filters "Name=subnet-id,Values=$SUBNET_ID" --query 'Subnets[].SubnetId'
aws ec2 describe-route-tables --filters "Name=route-table-id,Values=$RT_ID" --query 'RouteTables[].RouteTableId'
aws ec2 describe-security-groups --filters "Name=group-id,Values=$SG_ID" --query 'SecurityGroups[].GroupId'
aws ec2 describe-volumes --filters "Name=volume-id,Values=$VOLUME_ID" --query 'Volumes[].VolumeId'
aws ec2 describe-addresses --filters "Name=public-ip,Values=$PUBLIC_IP" --query 'Addresses[].AllocationId'
aws ec2 describe-key-pairs --filters "Name=key-name,Values=$KEY_NAME" --query 'KeyPairs[].KeyName'
```

**DependencyViolation이 나오면** ENI 목록, RT 명시 연결, IGW 연결이나 다른 서비스의 의존성을 확인한다. 종료를 방금 요청했다면 해제가 끝날 시간을 둔 후 같은 ID만 다시 조회한다. 비용 반영은 리소스 상태보다 늦을 수 있다. 계정 소유자는 Billing에서 서비스·리전·사용 날짜와 크레딧 차감을 확인하고 확인 시각을 기록한다. [EC2 종료 동작](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/terminating-instances.html) · [퍼블릭 IPv4 과금](https://aws.amazon.com/vpc/pricing/)
