#!/usr/bin/env bash
# نسخة احتياطية كاملة لبيانات الشاهين عبر Supabase REST (تجاوز حد 1000 صف).
# الاستعمال:  bash backup.sh /path/to/backup-dir
set -euo pipefail

REPO="${REPO:-$HOME/Documents/Proj/0_0}"
OUT="${1:?usage: backup.sh <output-dir>}"
URL=$(grep -m1 '^NEXT_PUBLIC_SUPABASE_URL=' "$REPO/apps/web/.env.local" | cut -d= -f2- | tr -d '"'"'"' \r')
SRK=$(grep -m1 '^SUPABASE_SERVICE_ROLE_KEY=' "$REPO/apps/web/.env.local" | cut -d= -f2- | tr -d '"'"'"' \r')
mkdir -p "$OUT"

TABLES="admins ads ads_calendar ai_models_config app_settings brand_config categories
draft_issues editorial_notes email_sends errors_log feedback_ratings gifts gifts_scheduled
gifts_used pipeline_runs processed_items published_issues publishing_channels raw_items
sources subscribers"

api() { curl -sS -m 120 -H "apikey: $SRK" -H "Authorization: Bearer $SRK" "$@"; }

# العدد الحقيقي من ترويسة content-range (مرجع للتحقق)
count_of() {
  api -o /dev/null -D - -H "Prefer: count=exact" -H "Range: 0-0" \
    "$URL/rest/v1/$1?select=*" | tr -d '\r' | awk 'tolower($1)=="content-range:"{sub(/.*\//,"",$2); print $2}'
}

# ترتيب ثابت مطلوب فقط للجداول التي تتجاوز صفحة واحدة (وإلا تكرّرت/سقطت صفوف بين الصفحات).
# ليست كل الجداول فيها عمود id (مثل app_settings) — لذلك نجرّب ونتراجع.
order_param() {
  local t=$1
  api -o /dev/null -w '%{http_code}' "$URL/rest/v1/$t?select=id&limit=1&order=id.asc" \
    | grep -q '^200$' && echo "&order=id.asc" || echo ""
}

dump_table() {
  local t=$1 offset=0 limit=1000 n f ord tmp
  ord=$(order_param "$t")
  tmp=$(mktemp -d); trap 'rm -rf "$tmp"' RETURN
  while :; do
    f="$tmp/$(printf '%08d' "$offset").json"
    api -H "Range-Unit: items" -H "Range: ${offset}-$((offset+limit-1))" \
        "$URL/rest/v1/$t?select=*${ord}" -o "$f"
    n=$(jq 'if type=="array" then length else -1 end' "$f")
    if [ "$n" -lt 0 ]; then
      echo "  !! $t: رد غير متوقع — $(jq -c '.' "$f" | head -c 200)" >&2; return 1
    fi
    offset=$((offset+n))
    [ "$n" -lt "$limit" ] && break
  done
  jq -s 'add // []' "$tmp"/*.json > "$OUT/$t.json"
}

echo "الوجهة: $OUT"
fail=0
for t in $TABLES; do
  want=$(count_of "$t")
  dump_table "$t"
  got=$(jq 'length' "$OUT/$t.json")
  if [ "$got" = "$want" ]; then
    printf "  ✅ %-22s %s صف\n" "$t" "$got"
  else
    printf "  ❌ %-22s متوقع %s — نُسخ %s\n" "$t" "$want" "$got"; fail=1
  fi
done

# مستخدمو المصادقة (magic-link)
api "$URL/auth/v1/admin/users?per_page=1000" > "$OUT/auth_users.json"
printf "  ✅ %-22s %s مستخدم\n" "auth_users" "$(jq '.users|length' "$OUT/auth_users.json")"

cp "$REPO"/supabase/setup.sql "$OUT/" 2>/dev/null || true
mkdir -p "$OUT/migrations" && cp "$REPO"/supabase/migrations/*.sql "$OUT/migrations/" 2>/dev/null || true

echo
[ "$fail" -eq 0 ] && echo "تمّت النسخة بنجاح — تحقّق من كل الجداول ✅" || { echo "⚠️ فشل جدول أو أكثر — لا تكمل الإيقاف"; exit 1; }
