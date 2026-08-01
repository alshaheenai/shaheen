# Implementation Plan: نشر «الشاهين» على خادم VPS الإنتاجي (Phase 10)

**Branch**: `003-vps-deployment` | **Date**: 2026-06-18 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/003-vps-deployment/spec.md`

## Summary

نشر تطبيق «الشاهين» (وحدة `apps/web` الواحدة) على خادم Contabo (Ubuntu 24.04، `109.199.111.27`) كحاويتين عبر **Docker Compose**: حاوية التطبيق (Next.js 16 standalone) خلف **Caddy** الذي ينهي TLS ويجلب شهادة Let's Encrypt تلقائياً لـ `alshaheenai.com`. تُؤتمت الدورة اليومية عبر **crontab على المضيف** يدقّ نقاط `/api/cron/*` المحمية بترويسة `INGEST_SECRET` في مواعيد **توقيت الخليج**، مع تنبيه تيليجرام عند فشل أي مرحلة. التطبيق يبدأ تلقائياً بعد إعادة الإقلاع (`restart: unless-stopped` + إقلاع Docker)، والأسرار في `.env` على الخادم خارج git، ونسخ احتياطي مقتصر على `.env` + ملفات النشر (قاعدة البيانات مُدارة من Supabase). تحصين أساسي: `ufw` (22/80/443) + SSH بمفتاح فقط.

العمل ينقسم بوضوح إلى:
- **أ) قطع أُنشئها الآن في المستودع** (آمنة، غير حسّاسة): Dockerfile، docker-compose، Caddyfile، سكربتات cron/النسخ/التنبيه، runbook، وإصلاح كود توقيت النشر.
- **ب) تنفيذ على الخادم** (موقوف لإذن المالك، عبر «وكيل سيرفر» منفصل ببرومبت أطلبه عند الجهوزية): التزويد، DNS على Cloudflare، أوّل بناء/تشغيل، `setWebhook` لتيليجرام، تدوير المفاتيح، حسم المشترك التجريبي.

## Technical Context

**Language/Version**: TypeScript / Node.js (Next.js **16.2.9**). صورة التشغيل Node 22 (LTS) Alpine.

**Primary Dependencies**: Docker Engine + Compose plugin · Caddy v2 (حاوية رسمية) · مخرج Next.js `output: "standalone"`. لا تبعية تطبيق جديدة (مبدأ V).

**Storage**: Supabase مُدار (Postgres + RLS) خارجي — **لا تغيير سكيمة في هذه المرحلة**.

**Testing**: تحقّق حيّ (curl لنقاط cron مع/بدون السرّ، فحص المتصفّح للموقع، تشغيل دورة مضغوطة الأوقات). لا اختبارات وحدة جديدة للبنية التحتية؛ سكربت smoke اختياري في quickstart.

**Target Platform**: خادم Ubuntu 24.04 (Contabo VPS)، نسخة واحدة.

**Project Type**: خدمة ويب — وحدة نشر واحدة (`apps/web`).

**Performance Goals**: تحميل أوّلي < 3ث (SC-001) · تعافي العملية < 1د (SC-004) · حركة منخفضة (نشرة يومية).

**Constraints**: خدمتان فقط الآن (web + Caddy)؛ مواعيد بتوقيت الخليج (UTC+3) صريحة؛ أسرار خارج git؛ Cloudflare DNS-only أولاً.

**Scale/Scope**: صغير — قرّاء نشرة يومية، عدد واحد/يوم، عملية تطبيق واحدة.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| المبدأ | الحالة | ملاحظة |
|--------|--------|--------|
| I. التركيز التحريري | ✅ غير متأثّر | لا تغيير في المحرك/بوابة الصلة. |
| II. عربي عملي وعلامة مُدارة بالبيانات | ✅ غير متأثّر | لا تغيير محتوى/علامة. |
| III. Spec-First (غير قابل للتفاوض) | ✅ ملتزم | spec → clarify → plan → tasks → implement بالترتيب. |
| IV. الأمان افتراضياً | ✅ معزّز | RLS كما هي؛ أسرار خارج git؛ cron محمي بـ `INGEST_SECRET`؛ `ufw` + SSH بمفتاح؛ تدوير المفاتيح قبل الإطلاق (موقوف). النسخة الاحتياطية تحوي كل الأسرار → يجب أن يكون مكانها خاصاً/مشفّراً. |
| V. البساطة وتغييرات جراحية | ✅ ملتزم | Dockerfile + compose + Caddyfile + سكربتات صغيرة + runbook؛ بلا خدمات مضاربة (n8n لاحقاً). |
| VI. الإنسان في الحلقة | ✅ محفوظ بالتصميم القائم | تأكّد بالكود: زر «اعتماد» تيليجرام هو الوحيد الذي يُنشئ صف `published_issues`؛ cron النشر يقرأ صف اليوم فقط، وإلا 404 → لا نشر آلي لغير المُعتمد. |

**لا انتهاكات** — قسم Complexity Tracking يبقى فارغاً.

> **ملاحظة حاجزة (correctness, ليست انتهاكاً دستورياً):** البناء والنشر يحسبان التاريخ بـ UTC بينما المواعيد بتوقيت الخليج → خطر عدم تطابق `issue_date` يكسر النشر الآلي ليلياً. يُعالَج كمهمة كود حاجزة (انظر research.md / tasks). إصلاح جراحي ضمن مبدأ V.

## Project Structure

### Documentation (this feature)

```text
specs/003-vps-deployment/
├── plan.md              # هذا الملف
├── research.md          # Phase 0 — قرارات تقنية + المخاطر
├── data-model.md        # Phase 1 — لا كيانات DB جديدة (مبرّر)
├── quickstart.md        # Phase 1 — دليل تحقّق حيّ
├── contracts/
│   └── cron-schedule.md # عقد الجدولة → نقاط النهاية
└── tasks.md             # Phase 2 (/speckit.tasks — لاحقاً)
```

### Source Code (repository root)

قطع جديدة تُضاف (لا تُعاد هيكلة الموجود):

```text
.
├── docker-compose.yml          # جذر — خدمتان: web + caddy، شبكة داخلية، restart policy
├── Caddyfile                   # جذر — alshaheenai.com → reverse_proxy web:3000، HTTPS تلقائي
├── .dockerignore               # تقليص سياق البناء
├── apps/web/
│   ├── Dockerfile              # متعدّد المراحل: deps → build (مع ARG لقيم NEXT_PUBLIC_*) → runner standalone
│   ├── next.config.ts          # (تعديل) إضافة output: "standalone"
│   └── src/lib/time.ts         # (جديد) gulfDate() — تاريخ موحّد بتوقيت الخليج
├── (تعديل) src/lib/pipeline/run.ts   # استخدام gulfDate() لـ issue_date
├── (تعديل) src/app/api/cron/publish/route.ts  # استخدام gulfDate() في بحث اليوم
└── deploy/
    ├── crontab.example         # 4 مهام بتوقيت الخليج تدقّ /api/cron/* + تنبيه فشل
    ├── cron-run.sh             # غلاف: curl نقطة + فحص الحالة + تنبيه تيليجرام عند الفشل
    ├── backup.sh              # tar لـ .env + compose + Caddyfile → مخرج آمن (موثّق)
    ├── .env.production.example  # توثيق متغيّرات الإنتاج (بلا أسرار حقيقية)
    └── runbook.md              # خطوات الخادم (مصدر برومبت وكيل السيرفر): تزويد→تحصين→DNS→بناء→تشغيل→setWebhook→تحقّق→تدوير
```

**Structure Decision**: تبقى البنية «وحدة نشر واحدة» (`apps/web`). كل قطع البنية التحتية مُضافة في الجذر و`apps/web/` و`deploy/` دون لمس منطق التطبيق، عدا إصلاحين جراحيين لتوقيت النشر (`gulfDate`) ضروريين لصحة الأتمتة. ملفات `deploy/` هي المرجع لوكيل السيرفر؛ التنفيذ الفعلي على الخادم موقوف لإذن المالك.

## Complexity Tracking

> لا انتهاكات دستورية — لا يوجد ما يُبرَّر.
