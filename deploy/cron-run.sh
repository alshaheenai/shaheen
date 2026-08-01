#!/usr/bin/env bash
# الشاهين — غلاف تشغيل مهمة cron: يدقّ نقطة /api/cron/* محمية، وينبّه تيليجرام عند الفشل.
# الاستخدام:  cron-run.sh <endpoint> [json-body]
# مثال:       cron-run.sh ingest
#             cron-run.sh build-issue '{"candidateLimit":40}'
set -euo pipefail

ENDPOINT="${1:?usage: cron-run.sh <endpoint> [json-body]}"
BODY="${2:-{}}"

# حمّل البيئة من .env في جذر المستودع (بجانب docker-compose.yml).
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="${ENV_FILE:-$SCRIPT_DIR/../.env}"
set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

BASE_URL="${CRON_BASE_URL:-http://127.0.0.1:3000}"
URL="$BASE_URL/api/cron/$ENDPOINT"

notify() {
  # تنبيه تيليجرام لمحادثة الأدمن (best-effort؛ لا يُفشل المهمة).
  [ -n "${TELEGRAM_BOT_TOKEN:-}" ] && [ -n "${TELEGRAM_ADMIN_CHAT_ID:-}" ] || return 0
  curl -s --max-time 15 \
    "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage" \
    --data-urlencode "chat_id=${TELEGRAM_ADMIN_CHAT_ID}" \
    --data-urlencode "text=$1" >/dev/null || true
}

RESP="$(mktemp)"
trap 'rm -f "$RESP"' EXIT

CODE=$(curl -s -o "$RESP" -w "%{http_code}" -XPOST "$URL" \
  -H "x-ingest-secret: ${INGEST_SECRET:-}" \
  -H "content-type: application/json" \
  --data "$BODY" --max-time 290 2>/dev/null || echo 000)

SNIPPET="$(head -c 300 "$RESP" 2>/dev/null || true)"

# النشر بلا عدد مُعتمد لليوم يردّ 404 — سلوك صحيح، لا «خطأ».
if [ "$ENDPOINT" = "publish" ] && [ "$CODE" = "404" ]; then
  echo "[$ENDPOINT] 404 — لا عدد مُعتمد لليوم (تخطّي النشر)."
  exit 0
fi

if [ "$CODE" -ge 200 ] && [ "$CODE" -lt 300 ]; then
  echo "[$ENDPOINT] $CODE OK"
  exit 0
fi

echo "[$ENDPOINT] FAILED $CODE: $SNIPPET" >&2
notify "⚠️ فشل مهمة الشاهين: ${ENDPOINT} — رمز ${CODE}
${SNIPPET}"
exit 1
