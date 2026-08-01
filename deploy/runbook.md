# Runbook — نشر «الشاهين» على VPS (Phase 10)

دليل تشغيلي لنشر التطبيق على خادم Contabo (`109.199.111.27`, Ubuntu 24.04) وتشغيله دائماً.

> **⛔ = خطوة حسّاسة تتطلّب إذن المالك** (DNS، جعل الموقع عاماً، setWebhook، تدوير مفاتيح، حذف بيانات). تُنفّذ بوكيل سيرفر منفصل وبإذن صريح خطوة بخطوة.

**نموذج المعمارية:** خدمتا Docker Compose — `web` (Next.js standalone، مربوط على `127.0.0.1:3000`) خلف `caddy` (منافذ 80/443، TLS تلقائي). كرون المضيف يدقّ `http://127.0.0.1:3000/api/cron/*`. الأسرار في `.env` بالجذر (خارج git). القاعدة على Supabase المُدارة.

---

## 0) المتطلّبات المسبقة (محلياً، غير حسّاس)

- تحقّق محلّي من القطع منجز (انظر `quickstart.md` §أ): بناء الصورة وتقديم الموقع وبوابة cron.
- جهّز قيم `.env` الإنتاجية من `deploy/.env.production.example`.

## 1) ⛔ تزويد الخادم + تحصين أساسي

```bash
# كمستخدم جذر على الخادم
adduser shaheen && usermod -aG sudo shaheen          # مستخدم غير جذر
rsync --archive ~/.ssh/authorized_keys /home/shaheen/.ssh/   # مفتاح الدخول

# تحصين SSH: مفتاح فقط
sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config
sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin prohibit-password/' /etc/ssh/sshd_config
systemctl restart ssh

# جدار ناري: 22/80/443 فقط  (FR-017)
ufw allow OpenSSH && ufw allow 80/tcp && ufw allow 443/tcp
ufw --force enable

# منطقة زمنية = الخليج (لتطابق أوقات cron)
timedatectl set-timezone Asia/Riyadh
```

> ⚠️ تأكّد أن مفتاح SSH يعمل **قبل** تعطيل كلمة المرور حتى لا تُقفل خارج الخادم.

## 2) تثبيت Docker + Compose + تمكينه عند الإقلاع

```bash
curl -fsSL https://get.docker.com | sh
usermod -aG docker shaheen
systemctl enable docker            # يبدأ تلقائياً بعد الإقلاع (US3)
```

## 3) جلب الكود وتهيئة الأسرار

```bash
sudo -iu shaheen
git clone https://github.com/junkpro518/shaheen.git /opt/shaheen
cd /opt/shaheen
cp deploy/.env.production.example .env
chmod 600 .env
nano .env        # املأ القيم الحقيقية (Supabase/OpenRouter/Telegram/Resend/INGEST_SECRET…)
```

## 4) ⛔ ضبط DNS على Cloudflare (جعل الموقع عاماً)

- في Cloudflare: سجل **A** لـ `alshaheenai.com` → `109.199.111.27`، وضع **DNS only** (سحابة رمادية) أولاً. (سجل `www` اختياري — أضفه فقط مع توسيع Caddyfile ليشمل www، وإلا تتعطّل شهادته.)
- انتظر انتشار DNS (`dig +short alshaheenai.com` يُظهر IP الخادم).
- **لا تفعّل proxy (البرتقالي) الآن** — يُؤجَّل حتى نتأكد أن Caddy جلب شهادته؛ تفعيله لاحقاً يستلزم SSL=Full(strict).

## 5) ⛔ أوّل بناء وتشغيل (نشر عام)

```bash
cd /opt/shaheen
docker compose build          # يحقن NEXT_PUBLIC_* من .env كـ build args
docker compose up -d
docker compose logs -f caddy  # راقب جلب شهادة Let's Encrypt بنجاح
```

تحقّق: `https://alshaheenai.com/issues` من جهاز خارجي → 200 + شهادة صالحة؛ `http://` يُعاد توجيهه لـ `https://`.

## 6) تثبيت الجدولة (cron)

```bash
cd /opt/shaheen
# عدّل SHAHEEN في deploy/crontab.example ليكون /opt/shaheen ثم:
crontab deploy/crontab.example
crontab -l                    # تأكيد
# اختبار يدوي لمهمة:
deploy/cron-run.sh ingest
```

## 7) ⛔ ضبط Telegram setWebhook (تفعيل الأزرار في الإنتاج)

بعد أن يصبح الموقع عاماً بـ HTTPS، مرّة واحدة (يستبدل `scripts/tg-poll.mjs` المحلي):

```bash
source /opt/shaheen/.env
curl "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/setWebhook" \
  --data-urlencode "url=https://alshaheenai.com/api/telegram/webhook?secret=${INGEST_SECRET}"
# تأكيد:
curl "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/getWebhookInfo"
```

## 8) التحقّق التشغيلي (معايير القبول)

- **الموقع (US1):** خارجياً 200 + شهادة صالحة + إعادة توجيه HTTP→HTTPS.
- **الأتمتة (US2):** تشغيل المهام يدوياً → جمع→مسودّة→رسالة مراجعة في تيليجرام؛ اعتماد ثم `publish` → توزيع؛ بلا اعتماد → 404 لا توزيع.
- **الأمان:** `curl -XPOST https://alshaheenai.com/api/cron/ingest` بلا ترويسة → 401.
- **الصمود (US3):** `docker kill` لحاوية web → تعود تلقائياً؛ `sudo reboot` → الموقع والجدولة يعودان بلا تدخّل.
- **الشهادة:** Caddy جلبها وتتجدّد تلقائياً.
- **التنبيه:** افتعال فشل (سرّ خاطئ مؤقت) → وصول رسالة تيليجرام للأدمن.

## 9) النسخ الاحتياطي والاسترجاع (US4)

```bash
/opt/shaheen/deploy/backup.sh        # أرشيف يحوي .env + compose + Caddyfile + crontab
# انقل الأرشيف لمخزن خاص/مشفّر خارج الخادم. ⚠️ يحوي كل الأسرار — لا git أبداً.
```

**استرجاع على خادم فارغ:** كرّر §1–§3، استخرج `.env` وملفات النشر من آخر أرشيف بدل ملئها يدوياً، ثم §5–§7. القاعدة لا تُسترجَع (مُدارة من Supabase).

## 10) ⛔ ما قبل الإطلاق (حسّاس)

- **تدوير كل المفاتيح** (Supabase service_role/anon · OpenRouter · Telegram · Resend · INGEST_SECRET) وإلغاء الـ PAT المؤقت. أعد البناء بعد تغيير أي `NEXT_PUBLIC_*`.
- **حسم المشترك التجريبي** `alshaheendaily@gmail.com` (status=pending): احذفه أو أكّده بعد أن يعمل رابط التأكيد على الدومين الحيّ. *(حذف/تعديل بيانات)*
- راجع المؤجّلات (X، النشرة الجماعية T023).

---

## ملاحظات

- تغيير أي `NEXT_PUBLIC_*` يستلزم `docker compose build` ثانية (تُضمَّن وقت البناء)، لا إعادة تشغيل فقط.
- تحديث الكود: `git pull && docker compose build && docker compose up -d` (لا CI/CD آلي في هذه المرحلة).
- شهادات Caddy تبقى في volume `caddy_data` عبر إعادة التشغيل (لا إعادة إصدار غير ضرورية).
