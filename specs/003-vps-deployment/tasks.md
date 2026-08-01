# Tasks: نشر «الشاهين» على خادم VPS الإنتاجي (Phase 10)

**Input**: Design documents from `specs/003-vps-deployment/`
**Prerequisites**: [plan.md](./plan.md), [research.md](./research.md), [contracts/cron-schedule.md](./contracts/cron-schedule.md), [quickstart.md](./quickstart.md)

**نطاق هذه المهام = قطع المستودع فقط** (تُبنى وتُختبر محلياً). **تنفيذ الخادم موقوف لإذن المالك** ويُوثّق في `deploy/runbook.md` ثم يُنفَّذ بوكيل سيرفر منفصل — انظر القسم الأخير «Server Execution (Gated)».

**المسارات** نسبية لجذر المستودع. `apps/web/` يحوي التطبيق؛ `deploy/` و`docker-compose.yml` و`Caddyfile` في الجذر.

---

## Phase 1: Setup (تهيئة قطع النشر)

- [X] T001 تفعيل مخرج standalone في `apps/web/next.config.ts` (إضافة `output: "standalone"` مع الإبقاء على إعداد `turbopack.root`).
- [X] T002 [P] إنشاء `.dockerignore` في الجذر (استبعاد `node_modules`, `.next`, `.git`, `*.env*`, ملفات specs/docs غير اللازمة للبناء) لتقليص سياق البناء.
- [X] T003 [P] إنشاء `deploy/.env.production.example` يوثّق كل متغيّرات الإنتاج المطلوبة (Supabase URL/anon/service_role · OpenRouter · Telegram bot+admin chat · Resend · PostHog · Sentry · INGEST_SECRET · NEXT_PUBLIC_SITE_URL) بقيم نائبة بلا أسرار حقيقية.

---

## Phase 2: Foundational (إصلاح حاجز — يسبق كل شيء)

**حاجز:** بدون اتساق التوقيت ينشر cron 3ص خطأً (404 يومياً). يجب إنجازه أولاً.

- [X] T004 إنشاء `apps/web/src/lib/time.ts` بدالة `gulfDate(d?: Date): string` تُرجِع `YYYY-MM-DD` بتوقيت `Asia/Riyadh` عبر `Intl.DateTimeFormat("en-CA", { timeZone: "Asia/Riyadh" })`.
- [X] T005 [P] استبدال حساب اليوم بـ `gulfDate()` في `apps/web/src/lib/pipeline/run.ts` (السطر ~288: `issue_date`).
- [X] T006 [P] استبدال حساب اليوم بـ `gulfDate()` في `apps/web/src/app/api/cron/publish/route.ts` (بحث `published_issues` لليوم).
- [X] T007 تحقّق: `pnpm --filter web lint` يمرّ، وفحص يدوي/أمري بسيط أن `gulfDate()` تُرجِع تاريخ الخليج الصحيح قرب منتصف ليل UTC (مثال: `21:30Z` يونيو 18 → `2026-06-19`).

**Checkpoint:** البناء والنشر يتّفقان على «يوم العدد» بتوقيت الخليج.

---

## Phase 3: User Story 1 — الموقع العام على الدومين بـ HTTPS (P1) 🎯 MVP

**Goal:** تشغيل التطبيق كحاوية خلف Caddy يقدّم الموقع عبر HTTPS.
**Independent Test:** `docker compose build` ينجح، وتشغيل حاوية `web` يردّ `200` على `/issues` محلياً؛ على الخادم لاحقاً يظهر الموقع عبر HTTPS صالح.

- [X] T008 [US1] إنشاء `apps/web/Dockerfile` متعدّد المراحل على `node:22-alpine`: `deps` (pnpm install via corepack) → `build` (يستقبل `NEXT_PUBLIC_*` كـ `ARG`→`ENV` ثم `pnpm --filter web build`) → `runner` ينسخ `.next/standalone` + `.next/static` + `public` ويشغّل `node apps/web/server.js` بمستخدم غير جذر، منفذ 3000.
- [X] T009 [US1] إنشاء `docker-compose.yml` في الجذر: خدمة `web` (build من `apps/web/Dockerfile` مع `build.args` لقيم `NEXT_PUBLIC_*` من `.env`، `env_file: .env`, `restart: unless-stopped`, شبكة داخلية، بلا نشر منفذ للعموم) + خدمة `caddy` (`caddy:2-alpine`, `restart: unless-stopped`, منافذ 80/443, volumes: `caddy_data`/`caddy_config` + ربط `./Caddyfile`).
- [X] T010 [US1] إنشاء `Caddyfile` في الجذر: `alshaheenai.com` (و`www` اختياري) → `reverse_proxy web:3000` مع HTTPS/إعادة توجيه تلقائيين من Caddy.
- [ ] T011 [US1] تحقّق حيّ محلّي (quickstart §أ-١/٢): `docker compose build` ينجح؛ `docker compose up -d web` ثم `curl -I http://localhost:3000/issues` → `200`.

**Checkpoint:** صورة التطبيق تُبنى وتُقدّم الموقع؛ Caddy جاهز لإنهاء TLS على الخادم.

---

## Phase 4: User Story 2 — الأتمتة اليومية + تنبيه الفشل (P1)

**Goal:** crontab المضيف يدقّ النقاط الأربع بتوقيت الخليج، وينبّه تيليجرام عند الفشل، مع بقاء النشر محكوماً باعتماد بشري.
**Independent Test:** نداء النقاط يدوياً يعطي تسلسل جمع→مسودّة→مراجعة؛ نداء بلا سرّ → 401؛ افتعال فشل → تنبيه تيليجرام.

- [X] T012 [US2] إنشاء `deploy/cron-run.sh`: يستقبل اسم النقطة، ينفّذ `curl -XPOST` بترويسة `x-ingest-secret` من `.env`، يلتقط رمز HTTP؛ عند غير-2xx (عدا 404 للنشر الذي يُعامل إعلامياً «لا عدد لليوم») يرسل `sendMessage` لتيليجرام (`TELEGRAM_BOT_TOKEN`/`TELEGRAM_ADMIN_CHAT_ID`) بالمرحلة + الرمز + مقتطف الرد (يحقّق FR-016).
- [X] T013 [US2] إنشاء `deploy/crontab.example`: أربعة إدخالات بتوقيت الخليج (23:00 ingest · 00:00 build-issue · 00:30 send-review · 03:00 publish) تستدعي `cron-run.sh`، مع تعليق يوضّح ضبط منطقة المضيف على `Asia/Riyadh` (يحقّق العقد في contracts/cron-schedule.md).
- [ ] T014 [US2] تحقّق حيّ محلّي (quickstart §أ-٣): `curl` للنشر بلا ترويسة → `401`؛ بترويسة صحيحة → `404`/نتيجة؛ تشغيل `cron-run.sh` بسرّ خاطئ → وصول تنبيه تيليجرام.

**Checkpoint:** الدورة اليومية قابلة للأتمتة وبوابة الأمان والتنبيه تعملان.

---

## Phase 5: User Story 3 — الصمود عبر الأعطال وإعادة الإقلاع (P2)

**Goal:** التطبيق يعيد نفسه ويبدأ بعد الإقلاع.
**Independent Test:** `docker kill` لحاوية web → تعود تلقائياً؛ إعادة إقلاع الخادم → الموقع والجدولة يعودان (يُتحقّق على الخادم).

- [ ] T015 [US3] تأكيد `restart: unless-stopped` على الخدمتين في `docker-compose.yml` (من T009)، وتحقّق محلّي: `docker kill` لحاوية `web` ثم رصد عودتها تلقائياً. (تمكين Docker عند الإقلاع وإعادة إقلاع الخادم يُوثّقان في runbook ويُنفّذان على الخادم.)

**Checkpoint:** سياسة إعادة التشغيل تعمل محلياً؛ سلوك ما-بعد-الإقلاع موثّق للخادم.

---

## Phase 6: User Story 4 — نسخ احتياطي للإعدادات + استرجاع (P3)

**Goal:** نسخة آمنة لـ `.env`+ملفات النشر، وإجراء استرجاع موثّق.
**Independent Test:** `backup.sh` يُنتج أرشيفاً يحوي `.env`+compose+Caddyfile؛ اتباع runbook على خادم فارغ يستعيد التشغيل.

- [X] T016 [US4] إنشاء `deploy/backup.sh`: يحزم `.env` + `docker-compose.yml` + `Caddyfile` (+ `deploy/crontab.example`) في `tar.gz` مؤرّخ، يطبع تذكيراً بأن الأرشيف يحوي **كل الأسرار** ويجب نقله لمخزن خاص/مشفّر خارج الخادم وعدم التزامه في git (يحقّق FR-010 + مبدأ IV).

**Checkpoint:** آلية النسخ جاهزة؛ الاسترجاع يُوثّق في runbook (Phase 7).

---

## Phase 7: Polish — Runbook + التوثيق (قطع المستودع الأخيرة)

- [X] T017 تأليف `deploy/runbook.md` شاملاً (مصدر برومبت وكيل السيرفر): تزويد الخادم · تحصين (`ufw` 22/80/443 + SSH بمفتاح وتعطيل كلمة المرور، يحقّق FR-017) · تثبيت Docker + Compose + تمكينه عند الإقلاع · نسخ `.env` وملفات النشر · أوّل `docker compose build && up -d` · تحقّق الموقع · سلوك ما بعد الإقلاع (US3) · إجراء الاسترجاع من النسخة (US4/FR-011) — مع وسم كل خطوة حسّاسة بـ «⛔ تتطلّب إذن المالك».
- [X] T018 [P] تحديث `docs/HANDOFF.md`: Phase 10 — قطع المستودع جاهزة، تنفيذ الخادم موقوف لإذن المالك؛ مع ملاحظة إصلاح توقيت `gulfDate`.
- [ ] T019 commit لقطع المستودع برسالة واضحة (Dockerfile/compose/Caddy/deploy + إصلاح التوقيت + المواصفات).

---

## Server Execution (Gated) — خارج نطاق هذه المهام

تُوثّق في `deploy/runbook.md` (T017) وتُنفَّذ **بوكيل سيرفر منفصل ببرومبت يطلبه المالك**، كلٌّ يتطلّب إذناً صريحاً:

- ⛔ **G1** تزويد الخادم + تحصين `ufw`/SSH + تثبيت Docker.
- ⛔ **G2** ضبط DNS على Cloudflare (DNS-only) → `109.199.111.27`. *(جعل الموقع عاماً)*
- ⛔ **G3** أوّل بناء/تشغيل على الخادم وجلب شهادة Caddy والتحقّق العام.
- ⛔ **G4** ضبط `setWebhook` لتيليجرام على `https://alshaheenai.com/api/telegram/webhook` (research R10).
- ⛔ **G5** تدوير كل المفاتيح + إلغاء الـ PAT.
- ⛔ **G6** حسم المشترك التجريبي `alshaheendaily@gmail.com` (حذف/تأكيد) — *(حذف بيانات)*.

---

## Dependencies & Order

- **Setup (T001-T003)** ثم **Foundational (T004-T007)** قبل كل قصص المستخدم.
- **US1 (T008-T011)** هو الـ MVP — يعتمد على Setup. Dockerfile (T008) قبل compose (T009) قبل التحقّق (T011).
- **US2 (T012-T014)** مستقلّ عن US1 منطقياً لكنه يعتمد على وجود `.env` ونمط السرّ؛ يمكن تطويره بالتوازي بعد Foundational.
- **US3 (T015)** يعتمد على compose (T009).
- **US4 (T016)** مستقلّ (يعتمد على وجود ملفات النشر).
- **Polish (T017-T019)** بعد اكتمال قطع US1-US4.

## Parallel Opportunities

- T002, T003 بالتوازي (ملفات مختلفة).
- T005, T006 بالتوازي بعد T004.
- بعد Foundational: مسارا US1 وUS2 قابلان للتوازي (ملفات منفصلة: Dockerfile/compose/Caddy مقابل deploy/cron-*).
- T018 بالتوازي مع T017 (ملفان مختلفان) لكن قبل الـ commit T019.

## MVP Scope

**أصغر إطلاق ذو قيمة = Foundational + US1** (T001-T011): موقع يُبنى ويُقدَّم عبر HTTPS على الخادم. الأتمتة (US2) تليه مباشرةً لأنها جوهر «نشرة يومية».

---

## ملخّص

- **الإجمالي:** 19 مهمة مستودع + 6 خطوات خادم موقوفة (G1-G6).
- **حسب القصة:** Setup 3 · Foundational 4 · US1 4 · US2 3 · US3 1 · US4 1 · Polish 3.
- **حاجز مبكّر:** T004-T006 (إصلاح توقيت `gulfDate`).
- **التحقّق:** حيّ عبر quickstart؛ لا اختبارات وحدة جديدة عدا فحص `gulfDate` (T007).
