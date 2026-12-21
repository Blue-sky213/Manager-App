#!/usr/bin/env bash
# รันคำสั่ง build ใน CI · ถ้าพังเพราะเน็ต / เซิร์ฟเวอร์ภายนอก (เช่น 429 Too Many Requests) → ลองใหม่เอง
# พังเพราะโค้ด → ไม่ลองซ้ำ (เสียเวลาเปล่า) · log เก็บไว้ที่ $RUNNER_TEMP/step.log ให้ ci_error_summary.sh อ่าน
# ใช้: bash tool/ci_retry.sh flutter build apk --release
set -uo pipefail
log="${RUNNER_TEMP:-/tmp}/step.log"
net='429|Too Many Requests|Could not GET|Could not resolve|Connection reset|Connection refused|timed out|SocketException|HandshakeException|Gradle threw an error while downloading|50[234] |Service Unavailable|Bad Gateway'
for attempt in 1 2 3; do
  "$@" 2>&1 | tee "$log"
  code=${PIPESTATUS[0]}
  [ "$code" -eq 0 ] && exit 0
  if [ "$attempt" -lt 3 ] && grep -qE "$net" "$log"; then
    wait=$((attempt * 60))
    echo "::warning::เน็ต / เซิร์ฟเวอร์ภายนอกมีปัญหา (รอบ $attempt) → รอ ${wait} วินาทีแล้วลองใหม่"
    sleep "${CI_RETRY_SLEEP:-$wait}"
    continue
  fi
  exit "$code"
done
