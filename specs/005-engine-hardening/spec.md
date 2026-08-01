# Feature Spec (brief): Engine & Ops Hardening

**Status**: Draft · **Created**: 2026-06-26 · **Scope**: pipeline robustness + failure alerting + small bug fixes. Surgical changes; no new feature surface.

## Goal
Make the self-running daily cycle resilient and observable: survive transient AI-provider failures, alert the Editor on Telegram when a build is weak or a cron fails, and fix a few small correctness bugs surfaced by the 2026-06-26 audit. Decisions below were taken with the Editor in discussion.

## Background (decisions from 2026-06-26)
- The Editor reviews every issue on Telegram before publish — so quality fallbacks should **notify**, not block.
- Single Docker instance for the soft launch.

## Requirements

### R1 — Retry on OpenRouter calls (P1, the most important)
- **Problem**: `chatJSON()` in [openrouter.ts](apps/web/src/lib/openrouter.ts) does a single `fetch` with no retry (~line 91). One transient OpenRouter hiccup fails the **entire** daily build.
- **Fix**: wrap the OpenRouter HTTP call in a bounded retry — **3 attempts**, exponential backoff (e.g. ~1s/2s/4s), retry only on network errors / HTTP 429 / 5xx, not on a valid 4xx. Keep token/cost accounting (`recordUsage`) correct (count only the successful call).
- **Accept**: a simulated single 503 then success produces a normal issue; a persistent failure still throws after 3 tries with a clear error.

### R2 — Alert «اليوم ضعيف» when the relevance gate relaxes (P1)
- **Problem**: in [run.ts](apps/web/src/lib/pipeline/run.ts) (~line 200) when fewer than `MIN_SELECTABLE` (4) candidates pass `RELEVANCE_MIN`, the gate relaxes to the full ranked pool silently.
- **Fix**: when the gate relaxes, send a short Telegram message to the admin chat (reuse the existing `tg()` / send helper in [telegram.ts](apps/web/src/lib/telegram.ts)) — e.g. «⚠️ اليوم ضعيف: لم تتجاوز إلا N مادة بوابة الصلة؛ نُشر أفضل المتاح، راجع بعناية». Still build the issue (no blocking). Also keep recording the relax in `pipeline_runs.state` if not already.
- **Accept**: forcing a low-pass day triggers exactly one alert; a normal day triggers none.

### R3 — Alert the Editor on cron failure (P1)
- **Problem**: the nightly cron routes (`app/api/cron/{ingest,build-issue,send-review,publish}/route.ts`) run unattended; a failure is invisible.
- **Fix**: on an unhandled failure in any cron route, send a short Telegram alert to the admin chat («❌ فشلت دورة <المرحلة>: <السبب المختصر>») before returning the error response. Prefer one small shared helper over copy-paste. Keep it best-effort (the alert itself must not mask the original error).
- **Accept**: a deliberately failing cron step delivers one Telegram alert naming the stage.

### R4 — Word-safe clipping in the review message (fix)
- **Problem**: `formatReview()` in [telegram.ts](apps/web/src/lib/telegram.ts) uses a `clip()` (~line 24) that cuts mid-word; a cleaner `clipWords()` already exists in [telegram-channel.ts](apps/web/src/lib/publish/telegram-channel.ts).
- **Fix**: extract `clipWords()` to a shared spot and use it in `formatReview()`. No behavior change beyond cleaner cut points.
- **Accept**: a long review message no longer splits an Arabic word at the boundary.

### R5 — Move `TEST_EMAIL` out of code (fix)
- **Problem**: `TEST_EMAIL` is hardcoded in [email.ts](apps/web/src/lib/publish/email.ts) (~line 11).
- **Fix**: read it from an env var (e.g. `TEST_EMAIL`), document it in `.env.example`, keep the current value as the local default if you must, but no real address committed in source.
- **Accept**: grep shows no hardcoded address; test-mode email still targets the configured value.

### R6 — Editor «تعديل» link uses the real base URL (fix)
- **Problem**: the edit-link in `handleReviewAction()` ([telegram.ts](apps/web/src/lib/telegram.ts) ~line 164) falls back to a hardcoded `https://alshaheenai.com`, which misroutes on a non-prod domain.
- **Fix**: build the link from the same base-URL helper used elsewhere (`getBaseUrl()` / `NEXT_PUBLIC_SITE_URL` in [site.ts](apps/web/src/lib/site.ts)); avoid the hardcoded fallback to prod.
- **Accept**: with a staging `NEXT_PUBLIC_SITE_URL`, the edit button points to staging, not prod.

### R7 — Remove the test subscriber row (⛔ GATED — production data)
- **Problem**: a test subscriber `alshaheendaily@gmail.com` (status `pending`) sits in production `subscribers`.
- **Fix**: delete (or confirm) that row via the `supabase` MCP on the official project `tciiwpzkgtsoypuaghld`.
- **⛔ Requires the Editor's explicit go-ahead** before running. Not part of any autonomous run.
- **Accept**: the row is gone (or `active`); no other subscriber affected.

## Out of scope (deferred by decision)
- **#9 «أجّل» scheduling** → Phase 5 (review-mode + schedule UI). The button stays as-is; the Editor's manual review covers it meanwhile.
- **#4 spam throttle hardening** (DB-backed) → later, when load grows. In-memory throttle accepted for v1.
- **#2 key rotation + remove `junkpro518` from admins + revoke PAT** → final pre-launch step, tracked separately.
- **#12 reader rating UI** (Phase 9), **#13 UI polish**, **#7 banned-words blocking** → later.
- Full Sentry integration → Phase 9 (R3 covers the urgent need now).

## Verification
- `pnpm --filter web lint` clean; `next build` passes.
- Live: trigger each cron locally with a forced failure → Telegram alert arrives (R3). Force a low-relevance day → «اليوم ضعيف» alert (R2). Simulate one 5xx → build still succeeds (R1).
- No hardcoded test address remains (R5); edit link respects base URL (R6); review message clips on word boundaries (R4).

## Constitution alignment
- **V. Simplicity / surgical**: small, targeted edits; shared helpers over duplication; no new feature surface.
- **VI. Human-in-the-loop**: fallbacks notify the Editor, never auto-decide content.
- **IV. Security**: R5 removes a committed address; R7 is gated as a sensitive prod change.
