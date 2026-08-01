#!/usr/bin/env bash
# الشاهين — نسخة احتياطية للإعدادات/الأسرار (قاعدة البيانات مُدارة من Supabase).
# يحزم .env + ملفات النشر في أرشيف مؤرّخ.
# ⚠️ الأرشيف يحوي كل الأسرار — انقله إلى مخزن خاص/مشفّر خارج الخادم، ولا تلتزمه في git.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
OUT_DIR="${BACKUP_DIR:-$HOME/shaheen-backups}"
mkdir -p "$OUT_DIR"

STAMP="$(date +%Y%m%d-%H%M%S)"
ARCHIVE="$OUT_DIR/shaheen-config-$STAMP.tar.gz"

# الملفات المنسوخة (تتجاهل المفقود بهدوء).
FILES=(.env docker-compose.yml Caddyfile deploy/crontab.example)
PRESENT=()
for f in "${FILES[@]}"; do
  [ -e "$REPO_ROOT/$f" ] && PRESENT+=("$f")
done

if [ ${#PRESENT[@]} -eq 0 ]; then
  echo "لا ملفات للنسخ في $REPO_ROOT" >&2
  exit 1
fi

tar -czf "$ARCHIVE" -C "$REPO_ROOT" "${PRESENT[@]}"
chmod 600 "$ARCHIVE"

echo "✅ نسخة: $ARCHIVE"
echo "   تحوي: ${PRESENT[*]}"
echo "⚠️  تحوي أسراراً — انقلها لمخزن خاص/مشفّر خارج الخادم. لا تلتزمها في git."
