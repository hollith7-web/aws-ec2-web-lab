#!/usr/bin/env bash
# AWS CLI v2. Run in Git Bash, Linux or macOS, from the lab directory.
set -euo pipefail
umask 077
die() { echo "$*" >&2; exit 1; }
[[ $# -eq 3 ]] || die 'Usage: bash infra/provision.sh MY_IPV4/32 PUBLIC_KEY.pub NEW_STATE_DIRECTORY'
cidr=$1
pubfile=$2
state_dir=$3
[[ -r "$pubfile" && "$pubfile" == *.pub ]] || die 'A readable .pub key is required.'
ssh-keygen -lf "$pubfile" >/dev/null || die 'Invalid OpenSSH public key.'
[[ "$cidr" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}/32$ ]] || die 'SSH must use a single IPv4 address with /32.'
IFS=. read -r -a octets <<< "${cidr%/32}"
for octet in "${octets[@]}"; do
    (( 10#$octet <= 255 )) || die 'Invalid IPv4 octet.'
done
command -v aws >/dev/null || die 'Install AWS CLI v2 first.'
export AWS_REGION="${AWS_REGION:-ap-southeast-2}"
export AWS_DEFAULT_REGION="$AWS_REGION" AWS_PAGER=""
call_aws() { MSYS2_ARG_CONV_EXCL='*' aws --region "$AWS_REGION" --output text "$@" | tr -d '\r'; }
ec2() { call_aws ec2 "$@"; }

caller=$(call_aws sts get-caller-identity --query Arn)
[[ "$caller" == arn:aws:iam::*:user/* || "$caller" == arn:aws:sts::*:assumed-role/* ]] || die 'Use a dedicated IAM user or assumed role.'
printf 'Caller: %s\nRegion: %s\nSSH: %s\n' "$caller" "$AWS_REGION" "$cidr"
existing=$(ec2 describe-vpcs --filters Name=tag:Project,Values=sydney-peer-web --query 'Vpcs[].VpcId')
[[ -z "$existing" || "$existing" == None ]] || die "A tagged lab VPC already exists: $existing. Inspect its inventory before a new run."
eligible=$(ec2 describe-instance-types --instance-types t3.micro --query 'InstanceTypes[0].FreeTierEligible')
[[ "$eligible" == True || "$eligible" == true ]] || die 't3.micro is not marked Free Tier eligible in this region.'
images=$(ec2 describe-images --owners amazon --filters 'Name=name,Values=al2023-ami-2023.*-kernel-*-x86_64' \
    'Name=state,Values=available' 'Name=free-tier-eligible,Values=true' \
    'Name=root-device-type,Values=ebs' 'Name=architecture,Values=x86_64' \
    --query 'Images[].[CreationDate,ImageId,RootDeviceName]' | LC_ALL=C sort -r)
IFS=$'\t' read -r image_date ami root_device <<< "$images"
[[ "$ami" == ami-* && "$root_device" == /dev/* ]] || die 'No eligible standard Amazon Linux 2023 x86_64 AMI found.'
az=$(ec2 describe-instance-type-offerings --location-type availability-zone --filters Name=instance-type,Values=t3.micro \
    --query 'sort_by(InstanceTypeOfferings,&Location)[0].Location')
[[ "$az" == "$AWS_REGION"[a-z] ]] || die "No suitable availability zone in $AWS_REGION."
printf 'AMI: %s (%s) | AZ: %s | EC2: 1 x t3.micro | EBS: 8 GiB gp3 | Public IPv4: 1\n' "$ami" "$image_date" "$az"
read -r -p 'Check your account plan/credits and this SSH source. Type CREATE to deploy: ' answer
[[ "$answer" == CREATE ]] || die 'Cancelled before resource creation.'
mkdir -- "$state_dir" || die 'Use a new state directory. Existing inventories must be kept.'
state="$state_dir/state.env"
: > "$state"
record() { printf '%s=%q\n' "$1" "$2" >> "$state"; printf '%s = %s\n' "$1" "$2"; }
run="peer-$(date -u +%Y%m%d%H%M%S)-$RANDOM"
tags() { printf 'ResourceType=%s,Tags=[{Key=Project,Value=sydney-peer-web},{Key=Name,Value=%s-%s}]' "$1" "$run" "$2"; }
trap 'echo "Stopped at line $LINENO. Keep $state and inspect Project=sydney-peer-web before retrying." >&2' ERR
record REGION "$AWS_REGION"
record RUN "$run"
record AMI "$ami"
record AZ "$az"
record KEY_NAME "$run-key"

vpc=$(ec2 create-vpc --cidr-block 10.81.0.0/16 --tag-specifications "$(tags vpc vpc)" --query Vpc.VpcId)
record VPC_ID "$vpc"
ec2 wait vpc-available --vpc-ids "$vpc"
subnet=$(ec2 create-subnet --vpc-id "$vpc" --cidr-block 10.81.1.0/24 --availability-zone "$az" \
    --tag-specifications "$(tags subnet public)" --query Subnet.SubnetId)
record SUBNET_ID "$subnet"
igw=$(ec2 create-internet-gateway --tag-specifications "$(tags internet-gateway igw)" --query InternetGateway.InternetGatewayId)
record IGW_ID "$igw"
ec2 attach-internet-gateway --vpc-id "$vpc" --internet-gateway-id "$igw"
rt=$(ec2 create-route-table --vpc-id "$vpc" --tag-specifications "$(tags route-table public-rt)" --query RouteTable.RouteTableId)
record RT_ID "$rt"
ec2 create-route --route-table-id "$rt" --destination-cidr-block 0.0.0.0/0 --gateway-id "$igw"
assoc=$(ec2 associate-route-table --route-table-id "$rt" --subnet-id "$subnet" --query AssociationId)
record ASSOC_ID "$assoc"
sg=$(ec2 create-security-group --vpc-id "$vpc" --group-name "$run-web" --description 'Public HTTP and single operator SSH' \
    --tag-specifications "$(tags security-group web-sg)" --query GroupId)
record SG_ID "$sg"
ec2 authorize-security-group-ingress --group-id "$sg" --protocol tcp --port 80 --cidr 0.0.0.0/0 \
    --tag-specifications "$(tags security-group-rule http)"
ec2 authorize-security-group-ingress --group-id "$sg" --protocol tcp --port 22 --cidr "$cidr" \
    --tag-specifications "$(tags security-group-rule ssh)"
pub64=$(base64 < "$pubfile" | tr -d '\r\n')
ec2 import-key-pair --key-name "$run-key" --public-key-material "$pub64" --cli-binary-format base64 \
    --tag-specifications "$(tags key-pair key)" --query KeyPairId
instance=$(ec2 run-instances --image-id "$ami" --instance-type t3.micro --count 1 --key-name "$run-key" \
    --subnet-id "$subnet" --security-group-ids "$sg" --associate-public-ip-address \
    --metadata-options HttpTokens=required,HttpEndpoint=enabled --credit-specification CpuCredits=standard \
    --block-device-mappings "DeviceName=$root_device,Ebs={VolumeSize=8,VolumeType=gp3,DeleteOnTermination=true,Encrypted=true}" \
    --tag-specifications "$(tags instance web)" "$(tags volume root)" "$(tags network-interface eni)" \
    --client-token "$run" --query 'Instances[0].InstanceId')
record INSTANCE_ID "$instance"
ec2 wait instance-running --instance-ids "$instance"
volume=$(ec2 describe-instances --instance-ids "$instance" --query 'Reservations[0].Instances[0].BlockDeviceMappings[0].Ebs.VolumeId')
record VOLUME_ID "$volume"
public_ip=$(ec2 describe-instances --instance-ids "$instance" --query 'Reservations[0].Instances[0].PublicIpAddress')
[[ "$public_ip" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "Public IP missing. Inspect $instance."
record PUBLIC_IP "$public_ip"
echo 'Waiting for EC2 status checks. Next, upload web/ via SSH as described in the README.'
ec2 wait instance-status-ok --instance-ids "$instance"
printf 'Network ready. Inventory: %s\n' "$state"
