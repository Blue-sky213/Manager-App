#!/usr/bin/env bash
# เขียนสรุป error ภาษาคนลงหน้า Summary ของรอบ CI (เปิดรอบใน Actions แล้วเห็นเลย ไม่ต้องไล่ log)
# ใช้: bash tool/ci_error_summary.sh "ชื่องาน"
set -u
name="$1"
log="${RUNNER_TEMP:-/tmp}/step.log"
out="${GITHUB_STEP_SUMMARY:-/dev/stdout}"
{
  echo "### ❌ error ของ $name"
  echo ""
  if [ ! -s "$log" ]; then
    echo "พังในขั้นที่ไม่ได้เก็บ log ไว้ → กดเข้า job นี้ดูขั้นที่มีกากบาทแดง"
  else
    if grep -qE '429|Too Many Requests|Could not GET|Connection reset|timed out|SocketException|Gradle threw an error while downloading|Service Unavailable|Bad Gateway' "$log"; then
      echo "**สาเหตุน่าจะเป็น:** เน็ต / เซิร์ฟเวอร์ภายนอกล่มชั่วคราว (ไม่ใช่โค้ดเรา) ลองใหม่เองแล้วยังไม่ผ่าน → รอสักพักแล้วกด *Re-run failed jobs*"
    elif grep -qE 'Some tests failed|\[E\]|tests? failed' "$log"; then
      echo "**สาเหตุน่าจะเป็น:** เทสไม่ผ่าน → ดูชื่อเทสด้านล่าง แล้วแก้โค้ด"
    elif grep -qE '^ *error •|error - ' "$log"; then
      echo "**สาเหตุน่าจะเป็น:** โค้ดมี error (analyze) → ดูไฟล์ / บรรทัดด้านล่าง"
    else
      echo "**สาเหตุ:** ดูบรรทัดด้านล่าง (ท้าย log)"
    fi
    echo ""
    echo '```'
    lines=$(grep -nE 'error|Error|ERROR|FAIL|What went wrong|\[E\]|Exception|429' "$log" | tail -n 25)
    if [ -n "$lines" ]; then echo "$lines"; else tail -n 40 "$log"; fi
    echo '```'
  fi
  echo ""
} >> "$out"
