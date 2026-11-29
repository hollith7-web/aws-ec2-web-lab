# 동료평가 #16 · 병목 분석, ALB 도입 판단, 비용 추적

2026년 11월 29일 시드니(`ap-southeast-2`)의 하루 시연용 EC2 한 대(`t3.micro`, Nginx)에서 수집한 기록이다. 원래 제출용 서버는 [배포와 정리 기록](sydney-run.md)에 별도로 남아 있다.

| 평가자가 확인할 내용 | 증빙 |
| --- | --- |
| 외부에서 재현한 응답시간과 성공률 | [평상시 CSV](evidence/item16-http-baseline.csv) · [요청 증가 CSV](evidence/item16-http-sample.csv) · [회복 CSV](evidence/item16-http-recovery.csv) |
| 같은 기간의 CPU·네트워크 | [EC2 Linux 누적 카운터 CSV](evidence/item16-host-counters.csv) |
| 사용량에 따른 확장 판단 | [확장 판단과 ALB 적용 방법](#확장-판단과-alb-적용-방법) |
| 조회된 AWS 비용과 예상 비용 | [AWS Cost Explorer CSV](evidence/item16-aws-cost-explorer.csv) · [비용 추적과 대응](#비용-추적과-대응) |

## 외부 응답시간과 EC2 메트릭

실습자 PC에서 시연 EC2의 퍼블릭 IPv4로 `GET /health`를 보냈다. 연결할 때마다 새 TCP 연결을 열고 응답 본문을 다 읽을 때까지의 시간을 측정했다. HTTP 상태가 200이면서 본문이 `OK`인 요청만 성공으로 집계했다. 평상시 20건, 요청 증가 구간 100건, 회복 구간 20건을 수집하도록 설정했다. 각 구간은 20초를 목표로 했으며, CPU·네트워크 계측은 앞뒤 SSH 수집 시간까지 포함한다.

| 구간 · 요청 시작 시각(KST) | 성공/전체 | p50 / p95 / 최대 (ms) | CPU 평균 | 네트워크 수신 / 송신 (KiB/s) |
| --- | ---: | ---: | ---: | ---: |
| 평상시 · 20:08:28~20:08:47 · 목표 1건/초 | 20/20 | 578.5 / 713.1 / 725.0 | 0.68% | 0.55 / 0.58 |
| 요청 증가 · 20:08:57~20:09:17 · 목표 5건/초 | 100/100 | 578.2 / 722.4 / 1,657.7 | 0.97% | 2.16 / 2.39 |
| 회복 · 20:09:27~20:09:46 · 목표 1건/초 | 20/20 | 594.2 / 674.2 / 674.7 | 0.68% | 0.55 / 0.58 |

**판단**  총 140건이 모두 성공했다. 요청 증가 구간에서 네트워크 수신·송신은 각각 약 4배로 올랐고, p95는 713.1ms에서 722.4ms로 9.3ms 증가했다. 최대 응답 한 건은 약 1.66초였지만 전체 p95의 변화가 작고 CPU 평균은 1% 미만이라 이 측정 구간에서 지속적인 자원 포화는 관측되지 않았다. 최대값의 원인은 이 로그만으로 특정할 수 없다. 한 위치에서 작고 고정된 응답을 짧게 확인한 결과이므로 실서비스의 최대 처리량이나 장시간의 성능을 추정하는 데 쓰기 어렵다. 이번 측정만으로는 성능을 위해 즉시 ALB를 도입할 근거가 부족하다.

- **응답시간**은 실습자 PC에서 본 전체 왕복 시간이다. p50은 중앙값, p95는 성공 요청 시간을 오름차순 정렬했을 때 `ceil(0.95 × 성공 요청 수)`번째 값이다. 인터넷 지연과 TCP 연결 시간이 포함된다.
- **CPU**는 EC2 안에서 `/proc/stat`의 구간 전후 tick 차이로 구했다. `(user + nice + system + irq + softirq)의 증가량 ÷ 전체 tick 증가량 × 100`이다. 전체 tick에는 idle·iowait·steal도 들어가며, guest tick을 따로 더하지 않았다. 두 vCPU를 합친 구간 평균이다.
- **네트워크**는 EC2의 기본 라우트 인터페이스에서 `rx_bytes`, `tx_bytes` 증가량을 구간 길이로 나눴다. KiB/s 기준이며 SSH 수집과 기타 트래픽도 포함된다. AWS 과금용 전송량은 Billing에서 확인한다.
- 응답 재현은 Python 3에서 `python scripts/sample-http.py <내-시연-서버-IP> baseline baseline.csv`로 실행한다. `sample`과 `recovery` 구간도 같은 방식으로 실행하고, 앞뒤에서 `/proc/stat`, `/proc/uptime`, `/sys/class/net/<인터페이스>/statistics/{rx_bytes,tx_bytes}`를 각각 기록한다. 장기 추세는 **EC2 → 인스턴스 → 모니터링**의 `CPUUtilization`, `NetworkIn`, `NetworkOut`, `CPUCreditBalance`를 외부 응답 로그의 UTC 시각과 맞춰 본다. EC2 기본 모니터링의 일반 지표는 5분 단위이므로, 이번 20초 안팎의 비교는 호스트 카운터를 사용했다. CloudWatch 네트워크 지표는 5분 합계 바이트를 300으로 나누면 B/s다. [EC2 CloudWatch 지표](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/viewing_metrics_with_cloudwatch.html)

## 확장 판단과 ALB 적용 방법

한 대에 모든 요청이 몰리며 한 대가 멈추면 전체 서비스가 중단되는 구조다. 실제 포화를 판정할 때는 외부 p95와 실패율을 먼저 보고, **같은 시간대**의 CPU·CPU 크레딧·네트워크를 대조한다.

| 관찰한 상황 | 어디를 먼저 확인할지 |
| --- | --- |
| p95와 오류율이 오르면서 CPU도 지속 상승 | Nginx 요청량과 EC2 CPU를 대조한다. T3 Standard에서는 `CPUCreditBalance`가 소진되면 CPU 평균이 낮아 보여도 성능 제한이 걸릴 수 있으므로 함께 확인한다. |
| CPU 여유가 있는데 외부 p95와 네트워크가 함께 증가 | 응답 크기와 바이트/초, 패킷/초를 비교한다. 예약된 네트워크 한도의 초과 여부를 확인할 수 있다면 ENA allowance 지표도 본다. EC2 내부 응답과 외부 응답을 비교해 지연 범위를 좁힌다. |
| p95만 오르고 CPU와 네트워크 변화가 작음 | Nginx 응답 처리 시간, 접속 대상, DNS·클라이언트 네트워크 등을 확인한다. EC2를 두 대로 늘리기 전에 원인을 좁힌다. |
| 장애 하나에도 사이트가 계속 열려야 함 | 현재 부하가 낮아도 가용성 요구를 근거로 두 AZ와 ALB를 검토한다. |

도입을 검토하는 예시 기준은 **외부 p95가 같은 조건의 평상시보다 2배 이상인 상태 또는 실패율 1% 이상이 5분 구간 세 번 연속**이고, 서버 메트릭과 반복 검증이 그 원인을 뒷받침하는 경우다. 운영 서비스라면 사용자 목표 응답시간과 오류 허용치에 맞춰 기준을 다시 정한다.

1. 시드니의 서로 다른 두 가용 영역에 ALB용 **퍼블릭 서브넷**을 하나씩 둔다. 같은 Nginx와 콘텐츠를 배포한 EC2 두 대를 각각 다른 AZ에 배치한다. 백엔드는 사설 주소로 등록할 수 있다. 사설 서브넷에서 새 인스턴스가 필요로 하는 패키지는 미리 준비한 AMI 등으로 공급한다.
2. **EC2 → 대상 그룹**에서 유형 `Instances`, 프로토콜 `HTTP:80`, 헬스체크 `/health`, 성공 코드 `200`을 지정하고 두 인스턴스를 등록한다. 두 대상이 `healthy`가 될 때까지 확인한다.
3. **EC2 → 로드밸런서**에서 인터넷 연결형 Application Load Balancer를 생성하고 `HTTP:80` 리스너를 대상 그룹으로 연결한다. ALB의 보안 그룹은 외부 HTTP를 받고, EC2의 웹 80번 인바운드는 **ALB 보안 그룹**에서 오는 연결만 허용한다. 방문자는 개별 EC2의 IP 대신 ALB의 공통 DNS로 접속한다.
4. 적용 후 동일한 방식으로 외부 p95·오류율을 다시 잰다. **ALB와 대상 그룹 → 모니터링**에서 `HealthyHostCount`, `RequestCountPerTarget`, `TargetResponseTime` p95, `HTTPCode_Target_5XX_Count`를 같은 시간대에 확인한다. `TargetResponseTime`은 ALB가 대상에 요청을 보낸 뒤 응답 헤더가 시작되기까지의 시간이다. 두 타깃 모두 요청을 받는지 개별 Nginx 접근 로그와 대조한다. 장애 테스트는 한 대상만 일시적으로 제외한 상태에서 건강한 다른 대상으로 `/health`가 계속 200인지 확인하고 복구한다.

위는 도입·검증 계획이다. 이번 보완에서 실제 측정한 대상은 EC2 한 대였으며 ALB와 추가 인스턴스의 적용 후 수치는 없다. [ALB 구성](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/application-load-balancers.html) · [ALB CloudWatch 지표](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/load-balancer-cloudwatch-metrics.html)

## 비용 추적과 대응

### AWS에서 실제로 조회한 값

AWS Settings의 **청구 → 프로젝트별 비용 → EC2 Web Lab → 보기**에서 Cost Explorer를 열고 `CSV로 다운로드`한 [원본 CSV](evidence/item16-aws-cost-explorer.csv)를 첨부했다. 조회일은 **2026-11-29 KST**다. 화면의 조회 기간은 **2026-11-01~2026-11-29 UTC**, 세분성은 **월별**, 그룹화 기준은 **서비스**였다. 표에는 **총비용 US$0.00**만 표시되고 서비스별 행은 없었다. AWS Settings 프로젝트 표의 당월 합계도 `—`였다. 이 수치는 해당 조회 시점에 화면에 표시된 값이다. 당일 시연 EC2·EBS·IPv4의 개별 사용분이나 최종 청구 금액은 이 CSV에서 확인할 수 없다. AWS Billing과 Cost Explorer는 적어도 하루에 한 번 데이터를 갱신한다. [AWS Settings 청구](https://docs.aws.amazon.com/accounts/latest/reference/view-billing-information.html) · [Billing과 Cost Explorer의 갱신 및 집계 차이](https://docs.aws.amazon.com/awsaccountbilling/latest/aboutv2/differences-billing-data-cost-explorer-data.html)

### 시드니 공개 단가로 계산한 하루 추정치

| 비용 항목 | 현재 시연 구성 | EC2 2대 + ALB 예시 |
| --- | ---: | ---: |
| Linux 공유 온디맨드 `t3.micro` · US$0.0132/시간 | 1대 × 24시간 = $0.3168 | 2대 × 24시간 = $0.6336 |
| gp3 8 GiB · US$0.096/GiB-월, 30일로 일할 근사 | $0.0256 | $0.0512 |
| 퍼블릭 IPv4 · US$0.005/주소-시간 | EC2 주소 1개 = $0.1200 | 백엔드 0개 + ALB 주소 2개 가정 = $0.2400 |
| ALB · US$0.0252/시간 | $0 | $0.6048 |
| ALB 사용량 · US$0.008/LCU-시간 | $0 | 평균 1 LCU 가정 = $0.1920 |
| **하루 추정 합계** | **$0.4624** | **$1.7216** |

크레딧·세금·전송 요금과 별도 유료 기능은 위 계산에 포함하지 않았다. LCU는 연결, 처리 바이트, 규칙 평가 등 실제 사용량에 따라 달라지며 공용 IPv4 수 역시 도입 후 다시 확인한다. 단가는 2026-11-29 확인한 시드니 AWS Price List 행의 SKU `HXWVK8ZBMBMGMVKN`(EC2), `QR74UAP3E9WUYT9B`(gp3), `M84CYHYUVJ4USFHD`(ALB), `6CFSD9EDEA5XS33F`(LCU) 및 AWS VPC 공개 단가를 사용했다. [시드니 EC2·EBS 단가 CSV](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonEC2/current/ap-southeast-2/index.csv) · [시드니 ELB 단가 CSV](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AWSELB/current/ap-southeast-2/index.csv) · [VPC IPv4 단가](https://aws.amazon.com/vpc/pricing/) · [ALB 요금 기준](https://aws.amazon.com/elasticloadbalancing/pricing/)

### 예상 못 한 금액이 생겼을 때

1. **Billing and Cost Management → Bills**에서 청구 월을 고르고 **서비스별 요금 → 서비스 → 리전** 순으로 펼친다. **Cost Explorer**에서는 날짜를 일별로 바꾸고 시드니로 좁힌 뒤, 먼저 **서비스**, 다음으로 **사용 유형(Usage type)**을 기준으로 그룹화해서 CSV를 저장한다. 크레딧이 상계된 결과와 사용량 원인을 세부 내역에서 각각 확인한다.
2. 사용 유형에 따라 시드니 콘솔의 **EC2 인스턴스**(실행 시간), **EBS 볼륨·스냅샷**(남은 저장용량), **퍼블릭 IPv4·탄력적 IP**(주소 사용 시간), **로드밸런서**(실행 시간·LCU), **NAT Gateway**(실행 시간·처리 바이트)를 확인한다. `APS2-BoxUsage:t3.micro`, `APS2-EBS:VolumeUsage.gp3`, `APS2-LoadBalancerUsage`, `APS2-LCUUsage`는 이번에 확인한 시드니 단가표의 예시다. 정리 전에는 리전·이름·태그·리소스 ID로 과제 자원인지 확인한다.
3. 사용이 끝난 과제 EC2는 종료하고 루트 볼륨 삭제 여부를 확인한다. 남은 비사용 볼륨·스냅샷, 할당된 EIP, ALB나 NAT Gateway가 원인이라면 각 리소스의 필요 여부를 확인하고 정리한다. 삭제 전후 콘솔 기록을 남기고, 청구 데이터가 갱신된 다음 같은 조건으로 다시 내보내 **새 사용량 증가가 멈췄는지** 확인한다. 이미 사용한 시간은 과거 내역에 남을 수 있다. [AWS Bills 확인 절차](https://docs.aws.amazon.com/awsaccountbilling/latest/aboutv2/getting-viewing-bill.html) · [Cost Explorer 필터](https://docs.aws.amazon.com/cost-management/latest/userguide/ce-filtering.html)
