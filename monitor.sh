root@a30610e1d8a0:/# cat /home/agent-admin/agent-app/bin/monitor.sh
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
