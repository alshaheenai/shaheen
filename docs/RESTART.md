# «الشاهين» — وثيقة إعادة التشغيل

> **اقرأ هذه أولاً عند العودة.** كُتبت **٢ أغسطس ٢٠٢٦** لحظة الإيقاف المؤقّت، بفحص حيّ للإنتاج وللسيرفر مباشرة، ومصمّمة لتعمل وحدها بعد شهور.
> خطة الإيقاف المقابلة: [`docs/SHUTDOWN-PLAN.md`](./SHUTDOWN-PLAN.md).
>
> **اختبار هذه الوثيقة:** هل يستطيع شخص لا يملك إلا هذا الملف + نسخة `.env.local` أن يعيد الشاهين للعمل؟ إن لم يستطع، فالوثيقة فاشلة.

---

> ## ⚠️ تحديث ٣٠ أغسطس ٢٠٢٦ — **تغيّر السيرفر**
>
> رُحّل المشروع من `13.140.187.42` إلى **`109.199.111.27`**، لأن السيرفر القديم أُلغي (كان يكلّف 13.17 شهرياً مقابل 7.82، ولم يبقَ عليه سوى هذا المشروع بعد حذف Minecraft).
>
> **ما تغيّر فعلياً:**
> - عنوان SSH وكل الأوامر في هذه الوثيقة — **حُدّثت كلها**.
> - سجلا A لـ`alshaheenai.com` و`www` في Cloudflare → `109.199.111.27` (ما زالا **DNS-only/سحابة رمادية**، وهو شرط تحدّي ACME).
> - شهادة Let's Encrypt أُعيد إصدارها تلقائياً في ٣٠ أغسطس (تنتهي ٢٨ نوفمبر ٢٠٢٦).
>
> **ما لم يتغيّر:** المسار `/root/shaheen` نفسه، وملف `/root/shaheen-cron.disabled` نفسه (نُسخ كما هو ويعمل بلا تعديل)، وقاعدة البيانات (Supabase سحابي، خارج السيرفر أصلاً)، وحالة الإيقاف المؤقّت (الكرون معطّل والويبهوك محذوف).
>
> **⏰ خلل التوقيت: حُلّ.** السيرفر الجديد أيضاً على `Europe/Berlin` فلم يُصلحه الترحيل، لكن أُضيفت مؤقتات systemd في [`infra/systemd/`](../infra/systemd/README.md) تثبّت المواقيت على توقيت الرياض وتصحّح نفسها عند التوقيت الصيفي. التفاصيل في §٦-ج.
>
> **بند مفتوح:** ترحيل قاعدة البيانات `supabase/migrations/0003_editorial_notes.sql` (ميزة «نصيحة الشاهين») **لم يُطبَّق على Supabase السحابي بعد** — طبّقه قبل استخدام الميزة.

---

## ١. ما هو الشاهين، وكيف كان يعمل يوم توقّف

نشرة ذكاء اصطناعي يومية عربية لروّاد الأعمال الخليجيين. كل المنطق في `apps/web` (Next.js 16، monorepo بـ pnpm). التركيز التحريري: «AI ← فرصة أو أداة يبنيها رائد أعمال»، مفروض بـ **بوابة relevance** في `lib/pipeline/run.ts`.

**الدورة اليومية** — أربع مهام كرون تضرب مسارات HTTP، كلها محميّة بترويسة `x-ingest-secret`:

```
جمع RSS        POST /api/cron/ingest        → raw_items
بناء العدد      POST /api/cron/build-issue   → تصنيف/تقييم ← بوابة صلة ← كتابة عربية ← draft_issues   [ينفق على OpenRouter]
إرسال للمراجعة  POST /api/cron/send-review   → مسوّدة + أزرار إلى تيليجرام الإدارة
النشر           POST /api/cron/publish       → مدونة أولاً، ثم بريد + قناة تيليجرام (يعتمدان على رابط المدونة)  [ينفق على Resend]
```

الاعتماد بضغطة زر في تيليجرام → `/api/telegram/webhook` (نشر/رفض/تأجيل/إيقاف/تعديل/إعادة توليد). **زر «إعادة توليد» يُعيد تشغيل المحرّك بالكامل وينفق على OpenRouter.**

---

## ٢. السيرفر — كيف تصل إليه وماذا يشاركه

```bash
ssh -i ~/.ssh/id_ed25519 claude@109.199.111.27
```

- **المزوّد: Contabo** — hostname `projects-vps` · Ubuntu 24.04 · 4 vCPU · 7.8GiB · 145GB
  *(**تغيّر السيرفر في ٣٠ أغسطس ٢٠٢٦.** كان المشروع على `13.140.187.42` (`projects-vps-2`) ثم رُحّل إلى هذا السيرفر قبل إلغاء الثاني. `HANDOFF.md` يسمّي القديم «AWS» — خطأ، كلاهما Contabo.)*
- المستخدم `claude` ضمن `sudo` و`docker`، وله `sudo` بلا كلمة مرور. **الدخول بمفتاح SSH فقط** (`PasswordAuthentication no`, `PermitRootLogin no`).
- **وثائق السيرفر الكاملة في مشروع منفصل:** `~/Documents/Proj/VPS/server-1/` — وقاعدته **موافقة صريحة قبل أي تعديل**.
- **نسخة Contabo التلقائية اليومية للـ VPS مفعّلة** — لكنها **لا تغطّي قاعدة البيانات**، فهي مُستضافة على Supabase السحابي خارج السيرفر.

**السيرفر مشترك بكثافة — لا تلمس ما ليس للشاهين:**

| النظام | ما هو | ملك الشاهين؟ |
|---|---|---|
| `infra-app-1` | حاوية الشاهين، `3000/tcp`، `restart=unless-stopped` | ✅ نعم |
| `/root/shaheen/` · `/etc/cron.d/shaheen` · `/var/log/shaheen-cron.log` | كود الشاهين وجدولته وسجلّه | ✅ نعم |
| راوترات Traefik `shaheen`, `shaheen-www`, `shaheen-http` | التوجيه | ✅ نعم |
| حاوية `traefik` + شبكة `proxy` + `myresolver` | بروكسي مشترك يمسك `80/443` لكل الدومينات | ❌ **لا** |
| `minecraft` · `minecraft-rcon-web` · `minecraft-admin-bot.service` | خادم Minecraft على `mc.mohammed518.com` | ❌ **لا** |
| ١٤ حاوية `supabase_*` | ستاك Supabase **محلي** لمشروع `seerah` — لا علاقة له بقاعدة الشاهين | ❌ **لا** |

> ⛔ **لا تشغّل `docker system prune` ولا `docker network rm proxy` على هذا السيرفر أبداً.**

---

## ٣. جرد الخدمات الخارجية

| الخدمة | المعرّف | الدور | الكلفة |
|---|---|---|---|
| **Contabo VPS** | `109.199.111.27` | يستضيف الحاوية خلف Traefik | متكرّر — **مشترك مع ١٥ مشروعاً آخر، يجب أن يبقى** |
| **Supabase (سحابي)** | `tciiwpzkgtsoypuaghld` · `eu-central-1` | قاعدة البيانات + المصادقة | تحقّق من الباقة |
| **OpenRouter** | نموذج لكل مهمة من جدول `ai_models_config` | كل نداءات الذكاء الاصطناعي | ~`$0.089`/يوم أثناء التشغيل |
| **Resend** | `news@alshaheenai.com` | تأكيد الاشتراك + النشرة | مجاني عند هذا الحجم |
| **Telegram** | `@AlShaheenAi_bot` (`8904615496`) · القناة `@AlShaheenAi` | مراجعة + نشر | مجاني |
| **Cloudflare** | `brit`/`jerome.ns.cloudflare.com` | DNS + Email Routing (MX) | مجاني |
| **Namecheap** | `alshaheenai.com` | مسجّل الدومين | مدفوع حتى **`2027-06-10`** |
| **PostHog** | مشروع سحابي | تحليلات | مجاني |
| **Sentry** | — | **غير مدمج فعلياً** — لا حزمة ولا تهيئة | — |
| **GitHub** | `alshaheenai/shaheen` — **عام** | الكود | مجاني |

---

## ٤. المفاتيح — أسماء فقط، لا قيم أبداً

المصدر الوحيد للقيم: `apps/web/.env.local` محلياً، و`/root/shaheen/infra/.env` (`600 root:root`) على السيرفر. **كلاهما خارج git.** فقدان الاثنين معاً = المشروع غير قابل للاستئناف عملياً.

| المفتاح | يصدره | سرّي | ملاحظة |
|---|---|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` · `NEXT_PUBLIC_SUPABASE_ANON_KEY` | لوحة Supabase | لا | **تُخبز وقت البناء** |
| `SUPABASE_SERVICE_ROLE_KEY` | لوحة Supabase | 🔴 نعم | يتجاوز RLS — أعلى نطاق ضرر |
| `OPENROUTER_API_KEY` | openrouter.ai | 🔴 نعم | |
| `RESEND_API_KEY` · `RESEND_FROM_EMAIL` | لوحة Resend | 🔴 المفتاح | |
| `TELEGRAM_BOT_TOKEN` · `TELEGRAM_ADMIN_CHAT_ID` | @BotFather | 🔴 التوكن | |
| `INGEST_SECRET` | من إنشائك | 🔴 نعم | سرّ مشترك يحمي المسارات الأربعة + الويبهوك |
| `NEXT_PUBLIC_SITE_URL` · `NEXT_PUBLIC_BRAND_NAME` | — | لا | **تُخبز وقت البناء** |
| `NEXT_PUBLIC_POSTHOG_KEY` · `NEXT_PUBLIC_POSTHOG_HOST` | PostHog | لا | |

**مفاتيح ميّتة** في `.env.local`/`.env.example` ولا يقرأها أي كود — آمن إلغاؤها: `SENTRY_DSN`, `NEXT_PUBLIC_SENTRY_DSN`, `X_API_*`, `X_ACCESS_*`, `REPLICATE_API_TOKEN`, `FAL_KEY`, `GITHUB_TOKEN`, `PRODUCTHUNT_TOKEN`, `WHATSAPP_TOKEN`, `WHATSAPP_PHONE_ID`.

> **إن اضطررت للتدوير:** ابدأ بـ `SUPABASE_SERVICE_ROLE_KEY` ثم `INGEST_SECRET` — أعلاهما نطاق ضرر. أي تغيير في `NEXT_PUBLIC_*` **يفرض إعادة بناء الصورة**، لا مجرّد إعادة تشغيل.

---

## ٥. حالة البيانات لحظة الإيقاف — ٢ أغسطس ٢٠٢٦

٢٢ جدولاً · **لا storage buckets** · النسخة الاحتياطية `6.9MB`.

| الجدول | صفوف | | الجدول | صفوف |
|---|---|---|---|---|
| `raw_items` | 2972 | | `email_sends` | 32 |
| `processed_items` | 2614 | | `published_issues` | **29** |
| `pipeline_runs` | 46 | | `sources` | 16 (١٣ فعّالاً) |
| `draft_issues` | 44 | | `errors_log` | 12 |
| `ai_models_config` | 9 | | `categories` | 7 |
| `app_settings` | 4 | | `subscribers` | **2** |
| `publishing_channels` | 2 | | `admins` · `brand_config` | 1 · 1 |
| `editorial_notes` · `gifts*` · `ads*` · `feedback_ratings` | 0 | | `auth_users` | 2 |

**علامات فارقة:**
- آخر عدد منشور: **`2026-07-31`** — نجحت القنوات الثلاث
- مسوّدتان `in_review` مجمّدتان عمداً: **`2026-08-01`** و**`2026-08-02`**
- آخر تشغيل للمحرك: `2026-08-01 21:15` بتوقيت السيرفر · إجمالي إنفاق OpenRouter: `$4.37`
- المدير الوحيد: `junkpro518@gmail.com` (magic-link)

**النسخ الاحتياطي:** `bash scripts/backup-supabase.sh <مجلد>` — يُصدّر الجداول الـ٢٢ + `auth_users` + ملفات المخطّط، ويقارن كل جدول بترويسة `count=exact` ويفشل إن اختلّ. **يُجزّئ إجبارياً**، لأن Supabase REST يقتطع صامتاً عند ١٠٠٠ صف.

---

## ٦. خطوات الاستئناف — بالترتيب

الحالة عند التوقّف: الحاوية **تعمل**، والموقع **حيّ**، والكرون **معطّل**، والويبهوك **محذوف**. الاستئناف عكس هذا فقط.

### أ) تحقّق أن الأساس ما زال قائماً

```bash
curl -sI https://alshaheenai.com | head -1        # متوقع: 200
dig +short alshaheenai.com                        # متوقع: 109.199.111.27
```

- **200؟** الحاوية نجت — تخطَّ إلى (ب).
- **502؟** الحاوية متوقفة → `ssh` → `cd /root/shaheen/infra && sudo docker compose start app`
- **لا استجابة؟** السيرفر أو Traefik ساقط — أصلحه قبل المتابعة (`sudo docker ps | grep traefik`).
- **Supabase موقوف؟** (يوقف الباقة المجانية بعد خمول) استأنفه من اللوحة. لا تفقد بيانات، لكن أعد التحقق من الجداول بعده.

### ب) أعِد الكرون

> ⚠️ **ليس `crontab -e`.** الجدولة ملف نظام: `/etc/cron.d/shaheen` (`644 root:root`، كل سطر ينفّذ كـ `root`).

```bash
ssh -i ~/.ssh/id_ed25519 claude@109.199.111.27
sudo mv /root/shaheen-cron.disabled /etc/cron.d/shaheen     # عكس خطوة الإيقاف ج١
sudo chown root:root /etc/cron.d/shaheen && sudo chmod 644 /etc/cron.d/shaheen
systemctl is-active cron                                     # يجب: active
```

**لو ضاع الملف، هذا محتواه الفعلي** (منقول حرفياً من الإنتاج ٢ أغسطس ٢٠٢٦ — استعمله كمرجع نهائي، لا `infra/crontab.example`):

```cron
CRON_TZ=Asia/Riyadh
SHELL=/bin/bash
0 21 * * * root IS=$(grep '^INGEST_SECRET=' /root/shaheen/infra/.env | cut -d= -f2-); curl -fsS -XPOST https://alshaheenai.com/api/cron/ingest -H "x-ingest-secret: $IS" >> /var/log/shaheen-cron.log 2>&1
15 21 * * * root IS=$(grep '^INGEST_SECRET=' /root/shaheen/infra/.env | cut -d= -f2-); curl -fsS -XPOST https://alshaheenai.com/api/cron/build-issue -H "x-ingest-secret: $IS" -H "content-type: application/json" -d '{}' >> /var/log/shaheen-cron.log 2>&1
45 21 * * * root IS=$(grep '^INGEST_SECRET=' /root/shaheen/infra/.env | cut -d= -f2-); curl -fsS -XPOST https://alshaheenai.com/api/cron/send-review -H "x-ingest-secret: $IS" >> /var/log/shaheen-cron.log 2>&1
0 7 * * * root IS=$(grep '^INGEST_SECRET=' /root/shaheen/infra/.env | cut -d= -f2-); curl -fsS -XPOST https://alshaheenai.com/api/cron/publish -H "x-ingest-secret: $IS" -H "content-type: application/json" -d '{}' >> /var/log/shaheen-cron.log 2>&1
```

### 🕐 ج) أصلح توقيت الكرون — عطل مؤكَّد

**سطر `CRON_TZ=Asia/Riyadh` أعلاه مُتجاهَل فعلياً.** توقيت السيرفر `Europe/Berlin`، وسجلّ `journalctl -u cron` يثبت أن المهام تطلق ٢١:٠٠ **بتوقيت برلين** = ٢٢:٠٠ بالرياض — متأخرة ساعة عن المقصود، **وساعتين في الشتاء** حين تصير برلين `CET (+01:00)`.

> **✅ حُلّت في ٣٠ أغسطس ٢٠٢٦ — استعمل [`infra/systemd/`](../infra/systemd/README.md) بدل الكرون.**
> ركّبها بالأوامر في ذلك الملف؛ ما تبقّى من هذا القسم شرحٌ لسبب الخلل، ولماذا رُفض الحلّان اللذان كانا مقترحين هنا.

**لماذا يُتجاهَل السطر:** `cron` في أوبونتو (`3.0pl1`) **لا يدعم `CRON_TZ` أصلاً** — لا وجود له في `man 5 crontab`. فالسطر ليس خاطئ القيمة، بل بلا أي أثر.

**⚠️ الحلّان اللذان كانا مقترحين هنا — كلاهما مرفوض:**

1. ~~«اكتب الأوقات بـ UTC: `0 18 * * *`»~~ — **خطأ صريح.** `cron` يقرأ الأوقات **بتوقيت السيرفر المحلي، لا UTC**. فـ`0 18` تعني ١٨:٠٠ في برلين = **١٩:٠٠ بالرياض**، لا ٢١:٠٠. هذا يجعل الخلل أسوأ: ساعتان مبكراً بدل ساعة متأخرة.
2. ~~`timedatectl set-timezone Asia/Riyadh`~~ — **خطر.** السيرفر (`109.199.111.27` منذ الترحيل) يستضيف **ستة عشر مشروعاً آخر**، وتغيير توقيته يزحزح جدولة كلٍّ منها.

**الحل المطبَّق:** مؤقتات systemd، لأن `OnCalendar` يقبل المنطقة الزمنية صراحةً ويعيد الحساب عند كل تحوّل توقيت صيفي وحده:

```
*-*-* 21:00:00 Asia/Riyadh
  → صيفاً: 20:00 CEST = 18:00 UTC
  → شتاءً: 19:00 CET  = 18:00 UTC     ← نفس اللحظة، بلا تدخّل
```

مُتحقَّق منه على السيرفر بـ`systemd-analyze calendar` لكلا الفصلين. **لا تركّب المؤقتات والكرون معاً** وإلا انطلقت كل مهمة مرتين.

**تحقّق بعد التركيب:** `systemctl list-timers 'shaheen-*' --all` و`journalctl -u 'shaheen@*' --since today`

### د) أعِد تسجيل ويبهوك تيليجرام

```bash
TOKEN=<TELEGRAM_BOT_TOKEN>
SECRET=<INGEST_SECRET>
curl -sS "https://api.telegram.org/bot$TOKEN/setWebhook" \
  --data-urlencode "url=https://alshaheenai.com/api/telegram/webhook?secret=$SECRET"
curl -sS "https://api.telegram.org/bot$TOKEN/getWebhookInfo"
```

### هـ) اختبار يدوي قبل ترك الآلة تعمل وحدها

```bash
SECRET=<INGEST_SECRET>
curl -XPOST https://alshaheenai.com/api/cron/ingest      -H "x-ingest-secret: $SECRET"
curl -XPOST https://alshaheenai.com/api/cron/build-issue -H "x-ingest-secret: $SECRET" \
     -H "content-type: application/json" -d '{}'
curl -XPOST https://alshaheenai.com/api/cron/send-review  -H "x-ingest-secret: $SECRET"
```
يجب أن تصلك مسوّدة على تيليجرام بأزرارها. **لا تعتمد أول عدد إلا بعد قراءته كاملاً** — قد يكون المحتوى بائتاً بعد شهور توقّف.

### و) نظافة ما بعد العودة

- **المسوّدتان القديمتان** — حارس `send-review` يرفض تلقائياً أي مسوّدة أقدم من «أمس»، فلن تُرسَلا. احذفهما أو انشرهما يدوياً.
- **بوابة العناصر البائتة** — `lib/pipeline/run.ts` يُسقط أي عنصر تاريخ نشره أقدم من **١٤ يوماً**. بعد توقّف طويل قد يجد أول بناء مرشّحين قلائل. **شغّل `ingest` قبل `build-issue`** كما في (هـ).
- **الفواتير** — راجع Contabo وSupabase وOpenRouter قبل ترك النظام يعمل من جديد.

---

## ٧. اختبار القبول — «هل عاد الشاهين فعلاً؟»

هذه هي **الفحوص نفسها** التي شخّصت بها الحالة يوم الإيقاف. مرورها كلها = العودة كاملة.

```bash
# ١) الموقع حيّ
curl -sI https://alshaheenai.com | head -1                         # 200

# ٢) الأرشيف يُعرض
curl -s https://alshaheenai.com/issues | grep -oE '/issues/2026-[0-9-]+' | head -3

# ٣) الإدارة محميّة
curl -sI https://alshaheenai.com/admin | head -1                   # 307 → /login

# ٤) الويبهوك مسجَّل ويشير للإنتاج
curl -sS "https://api.telegram.org/bot<TOKEN>/getWebhookInfo"
#    متوقع: url=https://alshaheenai.com/api/telegram/webhook · last_error_message=null

# ٥) الكرون يطلق فعلاً (وفي الوقت الصحيح بعد إصلاح §٦-ج)
ssh -i ~/.ssh/id_ed25519 claude@109.199.111.27 \
  'sudo journalctl -u cron --since "2 days ago" --no-pager | grep alshaheenai | tail -4'

# ٦) الفحص الحاسم — صباح اليوم التالي: صف جديد في pipeline_runs
URL=$(grep -m1 '^NEXT_PUBLIC_SUPABASE_URL=' apps/web/.env.local | cut -d= -f2-)
SRK=$(grep -m1 '^SUPABASE_SERVICE_ROLE_KEY=' apps/web/.env.local | cut -d= -f2-)
curl -sS -H "apikey: $SRK" -H "Authorization: Bearer $SRK" \
  "$URL/rest/v1/pipeline_runs?select=created_at&order=created_at.desc&limit=1"
#    يجب أن يكون اليوم أو أمس — لا 2026-08-01

# ٧) الإنفاق استؤنف (تأكيد أن المحرّك يعمل حقاً)
curl -sS -H "Authorization: Bearer <OPENROUTER_API_KEY>" https://openrouter.ai/api/v1/key
#    usage_daily > 0
```

---

## ٨. مطبّات معروفة — لا تكتشفها بالطريقة الصعبة

| المطبّ | التفصيل |
|---|---|
| **`CRON_TZ` بلا أثر** | `cron` في أوبونتو لا يدعمه إطلاقاً. **حُلّ** بمؤقتات systemd — `infra/systemd/`. انظر §٦-ج |
| **الكرون ليس `crontab -l`** | كلا المستخدمين `claude` و`root` بلا crontab. الملف الفعلي `/etc/cron.d/shaheen` بصيغة نظام (فيها حقل المستخدم) |
| **`NEXT_PUBLIC_*` تُخبز وقت البناء** | تُحقن في الحزمة المترجمة. تغييرها يستلزم `sudo docker compose up -d --build`؛ إعادة التشغيل لا تكفي. الباقي يُقرأ وقت التشغيل من `infra/.env` |
| **`/root/shaheen` يحتاج sudo** | المستخدم `claude` لا يستطيع `cd` إليه مباشرة — استخدم `sudo` |
| **سياق البناء = جذر الريبو** | لازم لملف قفل pnpm — `context: ..` و`dockerfile: apps/web/Dockerfile` |
| **`supabase/setup.sql` قديم** | ينقص أعمدة الرموز في `subscribers` وجدول `email_sends` كاملاً. الاستعادة من الصفر = بيانات النسخة + `0001`←`0002`←`0003` (كلها idempotent). **لا تعتمد على `setup.sql` وحده** |
| **Supabase REST يقتطع عند ١٠٠٠ صف** | صامتاً، بلا خطأ. أي تصدير يجب أن يُجزّئ ويقارن بـ `count=exact` — `scripts/backup-supabase.sh` يفعل ذلك ويفشل بصوت عالٍ |
| **ليست كل الجداول فيها `id`** | `app_settings` مثلاً. الفرز بـ `order=id` يفشل عليه — السكربت يجرّب ويتراجع |
| **السيرفر مشترك** | Traefik وMinecraft وستاك `seerah` عليه. لا `docker system prune` ولا `docker network rm proxy` |
| **`/api/subscribe` عام** | بلا سرّ مشترك؛ throttle في الذاكرة فقط. كل نداء = بريد Resend |
| **زر «إعادة توليد»** | رسالة مراجعة قديمة في محادثتك تظل أزرارها فعّالة؛ ضغطة = تشغيل كامل للمحرّك وإنفاق |
| **`docs/HANDOFF.md` مضلِّل** | أخطأ في ثلاث نقاط: زعم أن النشر لم يتم، وسمّى السيرفر «AWS» وهو Contabo، وقال إن `T023` لم تُبنَ وهي منشورة. **تحقّق من الحالة الحيّة قبل تصديق أي توثيق** |

---

## ٩. أين توقّف العمل — لو أردت المتابعة لا مجرّد التشغيل

- **مكتمل:** الأساس · جمع RSS · المحرك + بوابة الصلة · بوت المراجعة · تتبّع الكلفة · الهوية · **المرحلة ٧ نشر فعلي** (مدونة + قناة تيليجرام + اشتراك بتأكيد مزدوج) · **`T023` النشرة الجماعية للمشتركين** (`25bbc4a` — منشورة، خلافاً لما يقوله `HANDOFF.md`) · **المرحلة ١٠ نشر VPS** (حيّ منذ ٢٤ يونيو) · نصيحة الشاهين (`004`) · متانة المحرك (`005`) · حارس المسوّدات (`006`)
- **متبقٍّ:** المرحلة ٤ الهدايا · ٦ الصور · ٨ الموجز الأسبوعي · ٩ التحليلات والتقييمات · ~~إصلاح توقيت الكرون~~ ✅ (§٦-ج)
- **مؤجّل:** dedup دلالي · عقدة تحقّق · مصدر The Neuron · X (يحتاج API مدفوعاً ~$100+/شهر)
- **منهجية العمل:** Spec Kit — `/speckit.specify` ← `clarify` ← `plan` ← `tasks` ← `implement`. الدستور: `.specify/memory/constitution.md` v1.0.0
- **عمل غير مُلتزَم وقت الإيقاف:** ثلاثة worktrees تحت `.claude/worktrees/` — راجع `SHUTDOWN-PLAN.md` §أ٢
