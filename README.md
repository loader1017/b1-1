# 시스템 관제 자동화 스크립트 개발

> AI/SW 기초 — Linux와 OS 과제  
> Ubuntu 24.04 LTS · Docker (OrbStack) · Bash Shell Script

---

## 📋 목차

1. [개요](#개요)
2. [개발 환경](#개발-환경)
3. [Docker 환경 구성](#docker-환경-구성)
4. [요구사항 수행 내역](#요구사항-수행-내역)
   - [1. 기본 보안 및 네트워크 설정](#1-기본-보안-및-네트워크-설정)
   - [2. 계정/그룹/권한 체계](#2-계정그룹권한-체계)
   - [3. 애플리케이션 실행 환경 구성](#3-애플리케이션-실행-환경-구성)
   - [4. 시스템 관제 자동화 스크립트](#4-시스템-관제-자동화-스크립트-monitorsh)
   - [5. 자동 실행 cron 설정](#5-자동-실행-cron-설정)
5. [monitor.sh 소스코드](#monitorsh-소스코드)

---

## 개요

서버 장애 발생 시 로그 기반 원인 분석이 가능하도록 시스템 관제 자동화 환경을 구축한다.  
SSH 보안 설정, 방화벽 구성, 역할 기반 계정/권한 관리, 앱 실행 환경 구성, 모니터링 스크립트 개발 및 cron 자동화까지 전 과정을 직접 수행한다.

---

## 개발 환경

| 항목 | 내용 |
|------|------|
| OS | Ubuntu 24.04 LTS |
| 컨테이너 | Docker (OrbStack) |
| 스크립트 언어 | Bash |
| 제공 앱 | agent-app (PyInstaller 패키징 바이너리) |

---
## Docker 환경 구성

### 컨테이너 생성

OrbStack 환경에서 Ubuntu 24.04 컨테이너를 생성했다.
Ubuntu 22.04는 기본 GLIBC 버전(2.34)이 낮아 agent-app 실행 시 `GLIBC_2.38 not found` 오류가 발생해 24.04로 변경했다.

```bash
# Mac 터미널에서 실행
docker run -d --name agent-lab \
  --privileged \
  -p 20022:20022 \
  -p 15034:15034 \
  ubuntu:24.04 sleep infinity
```

| 옵션 | 의미 |
|------|------|
| `-d` | 백그라운드로 실행 |
| `--name agent-lab` | 컨테이너 이름 지정 |
| `--privileged` | UFW, SSH 데몬 실행에 필요한 권한 부여 |
| `-p 20022:20022` | Mac의 20022 포트 → 컨테이너의 20022 포트 연결 (SSH) |
| `-p 15034:15034` | Mac의 15034 포트 → 컨테이너의 15034 포트 연결 (APP) |
| `ubuntu:24.04` | 사용할 이미지 |
| `sleep infinity` | 컨테이너가 종료되지 않도록 유지 |

### agent-app 바이너리 복사

```bash
# Mac의 Downloads 폴더에 있는 agent-app을 컨테이너 안으로 복사
docker cp ~/Downloads/agent-app agent-lab:/tmp/agent-app
```

### 컨테이너 접속

```bash
# Mac 터미널에서 컨테이너 안으로 접속 (root 계정으로 진입)
docker exec -it agent-lab bash
```

| 옵션 | 의미 |
|------|------|
| `exec` | 실행 중인 컨테이너에 명령어 실행 |
| `-i` | 입력(stdin) 유지 |
| `-t` | 터미널 연결 |
| `bash` | bash 쉘로 접속 |

### 필수 패키지 설치

컨테이너 안(root)에서 실행:

```bash
# 패키지 목록 업데이트
apt-get update

# 필수 패키지 한 번에 설치
apt-get install -y sudo openssh-server ufw net-tools iproute2 procps curl acl cron vim
```

| 패키지 | 용도 |
|--------|------|
| `openssh-server` | SSH 서버 |
| `ufw` | 방화벽 |
| `iproute2` | `ss` 명령어 (포트 확인) |
| `procps` | `top`, `free` 명령어 (리소스 확인) |
| `acl` | `setfacl` 명령어 (ACL 권한 설정) |
| `cron` | 자동 실행 스케줄러 |

### SSH 초기화

```bash
# SSH 호스트 키 생성 및 데몬 실행 준비
mkdir -p /run/sshd
ssh-keygen -A
```

### agent-app 배치

```bash
# /tmp에 복사된 바이너리를 앱 디렉토리로 이동
cp /tmp/agent-app /home/agent-admin/agent-app/agent_app.py

# 실행 권한 부여
chmod +x /home/agent-admin/agent-app/agent_app.py

# 소유자 설정
chown agent-admin:agent-core /home/agent-admin/agent-app/agent_app.py
```

### 컨테이너 재시작 시 절차

컨테이너를 재시작하면 SSH, cron, 앱을 다시 실행해야 한다.

```bash
# 1. 컨테이너 시작
docker start agent-lab

# 2. 컨테이너 접속
docker exec -it agent-lab bash

# 3. SSH 재시작
/usr/sbin/sshd

# 4. cron 재시작
service cron start

# 5. 앱 실행 (agent-admin 계정으로)
su - agent-admin
/home/agent-admin/agent-app/agent_app.py
```

---
## 요구사항 수행 내역

### 1. 기본 보안 및 네트워크 설정

#### Docker 컨테이너 생성

#### SSH 설정

SSH 접속 포트를 기본값 22에서 **20022**로 변경하고, root 원격 로그인을 차단했다.

```bash
# /etc/ssh/sshd_config 수정 내용
Port 20022
PermitRootLogin no
```

설정 파일 수정 후 SSH 데몬을 재시작하고 포트 리슨 상태를 확인했다.

```bash
grep -E "^Port|^PermitRootLogin" /etc/ssh/sshd_config
ss -tulnp | grep sshd
```

> 📸 SSH 포트 변경 및 PermitRootLogin no 확인 스크린샷
> ![SSH 설정 확인](screenshots/ssh-config.png)

---

#### 방화벽(UFW) 설정

UFW를 활성화하고 **TCP 20022(SSH)**, **TCP 15034(APP)** 포트만 인바운드 허용했다.

```bash
ufw default deny incoming
ufw default allow outgoing
ufw allow 20022/tcp
ufw allow 15034/tcp
ufw --force enable
```

```bash
ufw status verbose
```

> 📸 UFW 활성화 및 포트 허용 확인 스크린샷
> ![UFW 상태](screenshots/ufw-status.png)

---

### 2. 계정/그룹/권한 체계

#### 계정 및 그룹 구성

| 계정 | 역할 | 소속 그룹 |
|------|------|-----------|
| agent-admin | 운영/관리, cron 실행자 | agent-common, agent-core |
| agent-dev | 개발/운영, monitor.sh 작성자 | agent-common, agent-core |
| agent-test | QA/테스트 | agent-common |

| 그룹 | 멤버 |
|------|------|
| agent-common | admin, dev, test |
| agent-core | admin, dev |

```bash
# 계정 생성
useradd -m -s /bin/bash agent-admin
useradd -m -s /bin/bash agent-dev
useradd -m -s /bin/bash agent-test

# 그룹 생성
groupadd agent-common
groupadd agent-core

# 그룹에 계정 추가
usermod -aG agent-common agent-admin
usermod -aG agent-common agent-dev
usermod -aG agent-common agent-test
usermod -aG agent-core agent-admin
usermod -aG agent-core agent-dev
```

> 📸 id agent-admin / id agent-dev / id agent-test 확인 스크린샷
> ![계정 그룹 확인](screenshots/id-check.png)

---

#### 디렉토리 구조 및 권한

```
/home/agent-admin/agent-app/     (AGENT_HOME)
├── upload_files/                → group: agent-common  (R/W)
├── api_keys/                    → group: agent-core    (R/W)
└── bin/
    └── monitor.sh

/var/log/agent-app/              → group: agent-core    (R/W)
```

```bash
# upload_files: agent-common 그룹 R/W
chown agent-admin:agent-common $AGENT_HOME/upload_files
chmod 2775 $AGENT_HOME/upload_files
setfacl -m g:agent-common:rwx $AGENT_HOME/upload_files
setfacl -d -m g:agent-common:rwx $AGENT_HOME/upload_files

# api_keys: agent-core 그룹만
chown agent-admin:agent-core $AGENT_HOME/api_keys
chmod 2770 $AGENT_HOME/api_keys
setfacl -m g:agent-core:rwx $AGENT_HOME/api_keys
setfacl -d -m g:agent-core:rwx $AGENT_HOME/api_keys

# /var/log/agent-app: agent-core 그룹만
chown root:agent-core /var/log/agent-app
chmod 2770 /var/log/agent-app
```

> 📸 ls -la 및 getfacl 결과 스크린샷
> ![디렉토리 권한](screenshots/dir-permission.png)

---

### 3. 애플리케이션 실행 환경 구성

#### 환경 변수 설정

`/home/agent-admin/.bashrc`에 아래 환경 변수를 등록했다.

```bash
export AGENT_HOME=/home/agent-admin/agent-app
export AGENT_PORT=15034
export AGENT_UPLOAD_DIR=$AGENT_HOME/upload_files
export AGENT_KEY_PATH=$AGENT_HOME/api_keys/t_secret.key
export AGENT_LOG_DIR=/var/log/agent-app
```

#### 키 파일 생성

```bash
echo "agent_api_key_test" > $AGENT_HOME/api_keys/t_secret.key
chown agent-admin:agent-core $AGENT_HOME/api_keys/t_secret.key
chmod 640 $AGENT_HOME/api_keys/t_secret.key
```

#### 앱 실행 결과

agent-admin 계정(일반 계정)으로 앱을 실행하여 Boot Sequence 5단계가 모두 `[OK]`로 출력되고 `Agent READY`가 확인되었다.

```
Starting Agent Boot Sequence...
[1/5] Checking User Account           [OK]
[2/5] Verifying Environment Variables [OK]
[3/5] Checking Required Files         [OK]
[4/5] Checking Port Availability      [OK]
[5/5] Verifying Log Permission        [OK]
------------------------------------------------------------
All Boot Checks Passed!
Agent READY
```

앱이 `0.0.0.0:15034` 로 LISTEN 상태임을 확인했다.

```bash
ss -tulnp | grep 15034
```

> 📸 Boot Sequence [OK] 및 Agent READY 확인 스크린샷
> ![앱 부팅](screenshots/boot-sequence.png)

> 📸 15034 포트 LISTEN 확인 스크린샷
> ![포트 확인](screenshots/port-listen.png)

---

### 4. 시스템 관제 자동화 스크립트 (monitor.sh)

#### 파일 위치 및 권한

| 항목 | 값 |
|------|-----|
| 경로 | `$AGENT_HOME/bin/monitor.sh` |
| 소유자 | agent-dev |
| 그룹 | agent-core |
| 권한 | 750 (rwxr-x---) |
| cron 실행 계정 | agent-admin (agent-core 소속이므로 실행 가능) |

```bash
chown agent-dev:agent-core $AGENT_HOME/bin/monitor.sh
chmod 750 $AGENT_HOME/bin/monitor.sh
```

#### 스크립트 동작 순서

```
1. Health Check  → agent_app.py 프로세스 확인 (실패 시 exit 1)
                 → TCP 15034 포트 LISTEN 확인 (실패 시 exit 1)
2. 방화벽 확인  → UFW 비활성 시 [WARNING] 출력 (종료하지 않음)
3. 리소스 수집  → CPU 사용률 / 메모리 사용률 / 디스크 사용률
4. 임계값 경고  → CPU > 20% / MEM > 10% / DISK > 80% 시 [WARNING]
5. 로그 기록    → /var/log/agent-app/monitor.log 에 한 줄 추가
6. 로그 관리    → 10MB 초과 시 최대 10개 파일 로테이션
```

#### 로그 포맷

```
[YYYY-MM-DD HH:MM:SS] PID:xxxxx CPU:xx% MEM:xx% DISK_USED:xx%
```

#### 실행 결과

> 📸 monitor.sh 실행 결과 콘솔 출력 스크린샷
> ![monitor 실행](screenshots/monitor-result.png)

#### monitor.log 누적 기록

> 📸 /var/log/agent-app/monitor.log 최근 라인 확인 스크린샷
> ![monitor 로그](screenshots/monitor-log.png)

---

### 5. 자동 실행 cron 설정

agent-admin 계정의 crontab에 매분 monitor.sh가 실행되도록 등록했다.

```bash
# crontab 등록
echo "* * * * * /home/agent-admin/agent-app/bin/monitor.sh" | crontab -u agent-admin -

# 등록 확인
crontab -u agent-admin -l
```

등록 후 1~2분 내에 `/var/log/agent-app/monitor.log`에 새 라인이 자동 누적되는 것을 확인했다.

```bash
tail -10 /var/log/agent-app/monitor.log
```

> 📸 crontab 등록 확인 및 1분 후 로그 자동 증가 스크린샷
> ![cron 설정](screenshots/crontab.png)

---

## monitor.sh 소스코드

```bash
#!/bin/bash

LOG_FILE="/var/log/agent-app/monitor.log"
APP_NAME="agent_app.py"
APP_PORT=15034
MAX_LOG_SIZE=$((10 * 1024 * 1024))

echo "====== SYSTEM MONITOR RESULT ======"
echo "[HEALTH CHECK]"

APP_PID=$(pgrep -f "$APP_NAME")
if [ -z "$APP_PID" ]; then
  echo "Checking process '$APP_NAME'... [FAIL]"
  exit 1
fi
echo "Checking process '$APP_NAME'... [OK] (PID: $APP_PID)"

PORT_CHECK=$(ss -tulnp | grep ":$APP_PORT ")
if [ -z "$PORT_CHECK" ]; then
  echo "Checking port $APP_PORT... [FAIL]"
  exit 1
fi
echo "Checking port $APP_PORT... [OK]"

echo ""
echo "[FIREWALL CHECK]"
UFW_STATUS=$(ufw status | grep "Status:" | awk '{print $2}')
if [ "$UFW_STATUS" != "active" ]; then
  echo "[WARNING] Firewall is not active"
else
  echo "Firewall is active"
fi

echo ""
echo "[RESOURCE MONITORING]"

CPU_IDLE=$(top -bn1 | grep "Cpu(s)" | awk '{print $8}' | cut -d'.' -f1)
CPU_USAGE=$((100 - CPU_IDLE))

MEM_TOTAL=$(free | grep Mem | awk '{print $2}')
MEM_USED=$(free | grep Mem | awk '{print $3}')
MEM_USAGE=$(( MEM_USED * 100 / MEM_TOTAL ))

DISK_USED=$(df / | tail -1 | awk '{print $5}' | tr -d '%')

echo "CPU Usage : ${CPU_USAGE}%"
echo "MEM Usage : ${MEM_USAGE}%"
echo "DISK Used : ${DISK_USED}%"

[ "$CPU_USAGE" -gt 20 ] && echo "[WARNING] CPU threshold exceeded (${CPU_USAGE}% > 20%)"
[ "$MEM_USAGE" -gt 10 ] && echo "[WARNING] MEM threshold exceeded (${MEM_USAGE}% > 10%)"
[ "$DISK_USED" -gt 80 ] && echo "[WARNING] DISK threshold exceeded (${DISK_USED}% > 80%)"

TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')
LOG_LINE="[$TIMESTAMP] PID:$APP_PID CPU:${CPU_USAGE}% MEM:${MEM_USAGE}% DISK_USED:${DISK_USED}%"
echo "$LOG_LINE" >> "$LOG_FILE"
echo ""
echo "[INFO] Log appended: $LOG_FILE"

if [ -f "$LOG_FILE" ]; then
  FILE_SIZE=$(stat -c%s "$LOG_FILE")
  if [ "$FILE_SIZE" -gt "$MAX_LOG_SIZE" ]; then
    for i in 9 8 7 6 5 4 3 2 1; do
      [ -f "${LOG_FILE}.$i" ] && mv "${LOG_FILE}.$i" "${LOG_FILE}.$((i+1))"
    done
    mv "$LOG_FILE" "${LOG_FILE}.1"
    [ -f "${LOG_FILE}.10" ] && rm -f "${LOG_FILE}.10"
  fi
fi
```
