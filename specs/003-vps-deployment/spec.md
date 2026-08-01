# Feature Specification: VPS Deployment (Phase 10 — النشر على الخادم)

**Feature Branch**: `003-vps-deployment`

**Created**: 2026-06-18

**Status**: Draft

**Input**: Deploy the existing single-unit Next.js app (`apps/web`) to the ready Contabo VPS so «الشاهين» runs continuously on its own infrastructure: served over HTTPS on its public domain, with the daily pipeline (ingest → build → review → publish) firing automatically on schedule, secrets held safely on the server, and a documented path to recover the host from a clean machine. Builds on `specs/001-baseline-as-built` and `specs/002-real-publishing` (the app, pipeline, Telegram bot, and publishing already work; this spec is about *running them in production*).

> **Builds on**: `001-baseline-as-built` (the running app + pipeline + admin) and `002-real-publishing` (blog + email + Telegram channel). Phase 10 changes *where and how* the existing app runs — from a developer laptop to an always-on server — without changing what it does.

> **Out of scope**: no new product features; no engine changes; no n8n yet (added later); X channel still deferred; the managed Supabase project is unchanged (no self-hosted database).

## Clarifications

### Session 2026-06-19

- Q: How should the Editor learn that a nightly scheduled job failed? → A: **Add a lightweight failure alert** — when a server-driven scheduled trigger fails (non-success response or no response), the server posts a short alert to the existing admin Telegram chat (the same chat used for review). No new alerting service; reuse the Telegram bot.

### Session 2026-06-18 (decisions pre-approved by the Editor; recorded here as resolved)

- Q: How is the app packaged and run on the server? → A: **Docker Compose**, with a reverse proxy (**Caddy**) terminating HTTPS. Compose currently contains **only two services: the app and Caddy** (n8n is added in a later phase).
- Q: What triggers the daily cadence in production? → A: **Host `crontab`** on the server hits the existing guarded `/api/cron/*` endpoints with the `INGEST_SECRET`, on the daily schedule (ingest 11:00 PM / build 12:00 AM / review 12:30 AM / publish 3:00 AM). No new scheduler service.
- Q: Where do secrets live in production? → A: In a single **`.env` file on the server, outside git**. Nothing secret is committed.
- Q: What is the backup strategy? → A: Supabase is **managed** (it backs up the database). The only server-side state worth backing up is the **`.env` + the compose/proxy config**; a copy of those is sufficient to rebuild the host.
- Q: How does the domain resolve and get HTTPS? → A: **Cloudflare DNS** points the domain at the server IP. Start in **DNS-only mode** (grey cloud) so the proxy can obtain its own TLS certificate directly; the Cloudflare **proxy (orange cloud) is enabled later** as a separate, gated step.
- Q: This is a deployment phase — who actually runs the server commands? → A: A **separate build/server session** executes everything. This spec set is the **paste-ready instruction source**; all concrete file contents and commands live inside the Phase 10 docs (`plan.md`, `quickstart.md`, `tasks.md`), not as live files in the repo.

## User Scenarios & Testing *(mandatory)*

Actors: the **Operator** (Mohammed, running the deployment from the build/server session and overseeing the gated cutover) and the **Reader** (public visitor who reaches the live site once it is public). The Editorial/Telegram human-in-the-loop gate from Phase 7 is unchanged — nothing publishes without approval.

### User Story 1 - The app runs continuously on the server (Priority: P1)

The «الشاهين» web app runs as a long-lived service on the Contabo VPS behind a reverse proxy, survives a server reboot, and is reachable over HTTP at the server IP for an initial private smoke test — all **before** any public DNS/HTTPS cutover.

**Why this priority**: Nothing else in Phase 10 matters until the app actually runs on the server. This is the foundation; it is also fully testable privately (by IP) without making the site public, so it can be verified behind a gate.

**Independent Test**: From the build session, bring the stack up on the server; confirm the app container is healthy, responds on its internal port through the proxy by IP, and comes back automatically after a `reboot` — with no public DNS involved yet.

**Acceptance Scenarios**:

1. **Given** the repo and a populated `.env` on the server, **When** the Operator brings the stack up, **Then** the app and proxy containers start and report healthy.
2. **Given** the stack is running, **When** the server is rebooted, **Then** both containers restart automatically without manual intervention.
3. **Given** the stack is running, **When** the Operator requests the app by server IP (private smoke test), **Then** the app responds and renders, while the site is **not yet** announced or linked publicly.
4. **Given** a populated `.env`, **When** the app is built, **Then** the public site URL and Supabase anon key are correctly baked into the client (the `NEXT_PUBLIC_*` build-time values are present), so the deployed client talks to the right backend.

---

### User Story 2 - The daily pipeline fires automatically on schedule (Priority: P1)

Once the app runs on the server, the daily cadence (ingest → build → review → publish) is driven by the server itself on the committed schedule, by securely calling the existing guarded endpoints — replacing the manual `curl` triggers used during development.

**Why this priority**: The newsletter's value is its **daily** rhythm. Without automatic scheduling the deployment is just a parked app. This is independently testable by triggering one scheduled job and confirming it ran end-to-end.

**Independent Test**: With the stack running, let (or force) the ingest job fire on schedule from the server; confirm new `raw_items` appear and the run is recorded — proving the server can authenticate to and drive its own endpoints. The human-in-the-loop publish gate remains: the publish job only distributes an **already-approved** issue.

**Acceptance Scenarios**:

1. **Given** the stack is running and the schedule is installed, **When** a scheduled job's time arrives, **Then** the server calls the matching guarded endpoint with the correct secret and the job executes.
2. **Given** a scheduled job runs, **When** it completes, **Then** its outcome is observable (data written / run recorded / log line), so the Operator can confirm success or failure.
3. **Given** the wrong or missing secret, **When** an endpoint is called, **Then** it is rejected — the schedule cannot be abused by an unauthenticated caller.
4. **Given** the publish job fires at 3:00 AM, **When** no issue has been approved, **Then** it does not invent or auto-publish anything (the Phase 7 human gate is preserved).
5. **Given** a scheduled job fails (endpoint returns an error or is unreachable), **When** the trigger completes, **Then** the Operator receives a short failure alert in the admin Telegram chat naming the job and the error; a successful job sends no alert.

---

### User Story 3 - The site is publicly reachable over HTTPS on its domain (Priority: P2)

After the private smoke test passes, the domain is pointed at the server and the site is served over valid HTTPS at its public address, so readers can open issue pages and subscribe. **This is the public-cutover step and is explicitly gated on the Operator's go-ahead.**

**Why this priority**: Going public is the visible goal, but it must come *after* the app and schedule are proven privately. It is deliberately a later, gated step because it is hard to reverse (DNS propagation, public exposure) and touches a Mohammed-only decision.

**Independent Test**: After the gate is approved and DNS is set (Cloudflare, DNS-only first), open the public domain in a browser with no auth; confirm a valid certificate and the live site; confirm an issue page and the subscribe page load publicly.

**Acceptance Scenarios**:

1. **Given** the private smoke test passed and the Operator approves the cutover, **When** DNS points the domain at the server (DNS-only), **Then** the proxy obtains a valid certificate and the site serves over HTTPS with no warning.
2. **Given** the site is public, **When** a reader opens a published issue's URL, **Then** the full Arabic issue renders with branding and no login.
3. **Given** the site is public, **When** the Operator later enables the Cloudflare proxy (orange cloud), **Then** it is done as a separate, explicit step and the site keeps serving correctly.
4. **Given** the cutover has not been approved, **When** the build session reaches the DNS step, **Then** it **stops and waits** rather than proceeding.

---

### User Story 4 - The host can be rebuilt from scratch (Priority: P3)

The deployment is reproducible: from a clean Ubuntu server plus the saved `.env` and config, the Operator can rebuild the running stack by following the documented quickstart, with no undocumented manual tweaks.

**Why this priority**: Protects against server loss or the need to migrate hosts. Lower priority than getting live, but essential before relying on the box for a real audience.

**Independent Test**: Treat the quickstart as the only source of truth; confirm every step needed to go from bare server → running stack is written down, and that the only secret input required is the backed-up `.env`.

**Acceptance Scenarios**:

1. **Given** a clean server and the saved `.env` + config, **When** the Operator follows the quickstart top to bottom, **Then** the stack comes up with no steps that exist "only in memory."
2. **Given** the managed Supabase project, **When** the host is rebuilt, **Then** no database restore is needed (the data lives in Supabase) — only app + schedule + secrets are reconstituted.
3. **Given** the `.env` is the sole secret artifact, **When** it is backed up, **Then** it is stored outside git and outside the repo working tree.

---

### Edge Cases

- **Build without secrets**: if the app is built before `.env` exists on the server, the `NEXT_PUBLIC_*` values are baked in empty and the live client points nowhere. The deploy sequence MUST place `.env` before the build step (see FR-011).
- **Certificate fails to issue**: if the proxy cannot obtain a certificate (DNS not propagated, or Cloudflare proxy enabled too early so the challenge can't reach the origin), the public step fails cleanly and the Operator can retry without breaking the private setup.
- **Reboot mid-cadence**: if the server reboots, containers come back automatically (US1), and the next scheduled job fires normally; a missed slot is simply skipped, not retried blindly.
- **Secret rotation**: if a key in `.env` changes, the app must be rebuilt/restarted for `NEXT_PUBLIC_*` changes to take effect (build-time inlining); runtime-only secrets need a restart. Rotation is a gated step.
- **Wrong timezone**: the schedule is meaningless if the server clock/zone differs from the intended cadence; the deploy MUST fix the server timezone (or express cron times in a known zone) so 11 PM means the intended 11 PM.
- **Port already in use / firewall closed**: the public ports (80/443) must be open and free for the proxy; a blocked port shows as an unreachable site even when containers are healthy.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The app MUST run on the VPS as a long-lived containerized service that restarts automatically after a crash or server reboot.
- **FR-002**: A reverse proxy MUST sit in front of the app and be the only component exposed on the public web ports; the app's own port MUST NOT be exposed publicly except through the proxy.
- **FR-003**: The running stack MUST consist of exactly two services for this phase — the app and the proxy — with room to add others (e.g. n8n) later without redesign.
- **FR-004**: The proxy MUST serve the public site over HTTPS with a valid, auto-renewing certificate once the domain points at the server.
- **FR-005**: The server MUST trigger the daily cadence automatically at the committed times (ingest 11:00 PM, build 12:00 AM, review 12:30 AM, publish 3:00 AM, server local time matching the intended zone).
- **FR-006**: Scheduled triggers MUST authenticate to the guarded endpoints using the shared `INGEST_SECRET`; unauthenticated calls MUST be rejected.
- **FR-007**: The publish trigger MUST preserve the Phase 7 human-in-the-loop gate — it distributes only an already-approved issue and never auto-creates or auto-approves content.
- **FR-008**: All secrets MUST live in a single `.env` file on the server, outside git and outside the repository working tree; no secret may be committed.
- **FR-009**: The deployment MUST be reproducible from the written quickstart: a clean server + the saved `.env` + the committed config is sufficient to bring the stack up, with no undocumented steps.
- **FR-010**: The backup procedure MUST cover the `.env` and the compose/proxy config (the only server-side state); it MUST rely on Supabase's managed backups for the database and require no database export.
- **FR-011**: The build/deploy sequence MUST ensure `.env` is present **before** the production build, so that build-time-inlined public values (`NEXT_PUBLIC_*`) are correctly baked into the client.
- **FR-012**: The server MUST be configured so that scheduled times reflect the intended cadence's timezone (explicit server timezone or timezone-qualified schedule).
- **FR-013**: Outcomes of scheduled jobs MUST be observable on the server (logs and/or recorded runs) so the Operator can confirm success or diagnose failure.
- **FR-014**: The following steps MUST be exposed as explicit STOP-and-wait gates for the Operator, not flowed through automatically: (a) public DNS cutover / making the site public, (b) any production database migration, (c) key/secret rotation, (d) any action that spends money or upgrades to a paid tier.
- **FR-015**: The public exposure MUST follow the Cloudflare sequence — DNS-only (grey) first so the proxy can obtain its certificate directly, with the Cloudflare proxy (orange) enabled only later as a separate gated step.
- **FR-017**: When a server-driven scheduled trigger fails (non-success response or no response from the endpoint), the server MUST post a short failure alert to the existing admin Telegram chat identifying the job, the time, and the error, reusing the existing Telegram bot. A successful job MUST NOT alert (alert on failure only, to avoid noise).
- **FR-016**: The deliverable of this phase MUST be the Phase 10 documents (spec/plan/quickstart/tasks) containing paste-ready file contents and commands; the actual infrastructure files (compose, proxy config, schedule entries, scripts) MUST be created by the separate build/server session, **not** committed into the repo by this advisory work.

### Key Entities *(include if feature involves data)*

- **Deployment host**: the Contabo VPS (`109.199.111.27`, Ubuntu 24.04). Holds the running stack, the `.env`, the schedule, and the proxy config. Stateless beyond `.env` + config (all durable data is in managed Supabase).
- **`.env` (server secrets)**: the single source of all runtime + build secrets on the server (Supabase, OpenRouter, Telegram, Resend, PostHog/Sentry, `INGEST_SECRET`, `NEXT_PUBLIC_SITE_URL`). Lives only on the server; backed up outside git.
- **Schedule (cadence)**: the set of timed triggers that call the guarded endpoints — the production replacement for manual `curl` triggers.
- **Public domain / DNS record**: the Cloudflare-managed name that maps the domain to the server IP; the switch that takes the site from private (IP-only) to public (HTTPS on domain).

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The app stays up across a deliberate server reboot — after reboot, the site responds again with no manual intervention.
- **SC-002**: At least one full daily cadence runs entirely server-driven (no manual `curl`): ingest, build, and review fire on schedule and their outcomes are visible.
- **SC-003**: Once public (after the gate), the domain serves over HTTPS with a valid certificate and no browser security warning.
- **SC-004**: A reader can open a published issue page and the subscribe page on the public domain with no login.
- **SC-005**: The host can be rebuilt from the quickstart using only the saved `.env` + config, with zero undocumented steps, and with no database restore required.
- **SC-006**: No secret appears anywhere in git history or the repository working tree after the phase is complete.
- **SC-008**: When a scheduled job is made to fail, a failure alert naming the job appears in the admin Telegram chat; when jobs succeed, no alert is sent.
- **SC-007**: Every one of the four gated actions (public cutover, production migration, key rotation, paid spend) is presented to the Operator as an explicit stop, and none happens without approval.

## Assumptions

- The VPS is provisioned and reachable (Contabo, `109.199.111.27`, Ubuntu 24.04) with root/sudo SSH access available to the Operator. (Standing up the box itself is out of scope.)
- The managed Supabase project (`tciiwpzkgtsoypuaghld`) remains the production database; no self-hosting and no schema change is required by Phase 10 itself (any future migration is a separate gated step).
- The public domain (`alshaheenai.com`, per brand) and its Cloudflare zone are available to the Operator to point at the server when the cutover gate is approved.
- The complete set of working secrets already exists in `apps/web/.env.local` from prior phases and will be transcribed into the server `.env`; key rotation before launch is a separate gated step (not assumed done here).
- A container runtime (Docker + Compose) can be installed on the server; the Operator has the access needed to install OS-level packages.
- The two-service stack (app + proxy) is sufficient for current load; scaling, multi-node, and CDN concerns are out of scope for this phase.
- The build/server session — not this advisory session — performs all server commands, file creation, and the eventual commit of any repo-tracked deployment config.

### Operational defaults (decided here; Editor may veto any)

- **Failure visibility**: when a server-driven scheduled trigger fails (non-2xx response or no response), the server posts a short failure alert to the existing admin Telegram chat — which job, when, and the error — reusing the Telegram bot (no new alerting service). The daily 12:30 AM review message remains a secondary heartbeat. Server/job logs cover detail. (See FR-017.)
- **SSH access**: the Operator reaches the server over key-based SSH (already in hand); standing up SSH is out of scope.
- **Code on the server**: the app is deployed by cloning the GitHub repo (`junkpro518/shaheen`) onto the server and building there; the repo carries no secrets (all secrets come from the server `.env`).
- **Hostname**: the apex domain serves the site; `www` redirects to the apex (single canonical URL).
- **Backup destination**: the `.env` + compose/proxy config copy is kept by the Editor **off the server and out of git** (e.g., a password manager or local vault); no automated off-site backup job in this phase.
