# NextStep Education Codex Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement all approved Codex review fixes (H1-DB, H2–H5, M1-SRI, M2–M13, L2–L8) across `migrations/003_codex_hardening.sql`, `index.html`, `nginx.conf`, `docker-compose.yml`, `.dockerignore`, `Dockerfile`, and `README.md`.

**Architecture:** Single-file vanilla HTML/CSS/JS frontend (`index.html`) backed by Supabase PostgreSQL + RLS + atomic RPC (`migrations/003_codex_hardening.sql`), served by unprivileged nginx in Docker. No framework or build step; `schema.sql` stays untouched.

**Tech Stack:** Vanilla HTML5/CSS3/ES2022, `@supabase/supabase-js@2.45.4`, PostgreSQL 15+ (Supabase), nginx-unprivileged, Docker Compose.

**Spec:** `docs/superpowers/specs/2026-12-22-codex-hardening-design.md`

## Global Constraints
- Do NOT edit `schema.sql`.
- Keep frontend in a single `index.html` with no framework, build step, or paid services.
- Escape all user-supplied content via `esc()` before rendering.
- Keep `anon` unable to read `leads`, `college_crm`, `lead_crm`, or `college_enrollment_summary`.

## Review Focus
- `003_codex_hardening.sql` must be rerunnable (`if not exists`, `create or replace`, `drop ... if exists`) and never fail on existing `schema.sql` / `001` / `002` objects.
- Phone validation must reject `"- - - - - - - -"` (10+ formatting characters with <10 digits) in both JS and Postgres.
- Missing CRM migration (`42P01`) vs network/permission errors must be distinguished; never show "Saved" when persistence failed.
- Native `<dialog>` modals must work with backdrop click, `Escape`, route change, and focus restoration.
- Filtered CSV exports & clipboard copies must sanitize leading `=+\-@\t\r` (including after leading whitespace) and omit internal notes by default.

---

### Task 1: Database Migration (`migrations/003_codex_hardening.sql`)
**Files:**
- Create: `d:\Edu\nextstep-education\migrations\003_codex_hardening.sql`

- [ ] **Step 1:** Add `age_group`, `consent_at`, `notice_version`, `enrolled_college_id` to `public.leads`, and `archived` (plus default `active = false`) to `public.colleges`.
- [ ] **Step 2:** Add `BEFORE INSERT` validation trigger on `public.leads` (force `created_at = now()`, `status = 'New'`, `consent_at = now()`, 10–15 digits check, valid `age_group`).
- [ ] **Step 3:** Harden `trg_sync_lead_enrolled_at` (enforce `status = 'Enrolled'` <-> `enrolled_at`), add server-side `updated_at`/`verified_at` triggers on `college_crm` and `lead_crm`.
- [ ] **Step 4:** Update `public.college_enrollment_summary` view (`coalesce(enrolled_college_id, college_id)`, include unassigned row) and add `public.save_lead_crm(...)` atomic RPC.
- [ ] **Step 5:** Add explicit `REVOKE`/`GRANT` statements for `anon` and `authenticated`.

### Task 2: Hosting & Docs (`nginx.conf`, `docker-compose.yml`, `.dockerignore`, `Dockerfile`, `README.md`)
**Files:**
- Modify: `d:\Edu\nextstep-education\nginx.conf`, `d:\Edu\nextstep-education\docker-compose.yml`, `d:\Edu\nextstep-education\.dockerignore`, `d:\Edu\nextstep-education\Dockerfile`, `d:\Edu\nextstep-education\README.md`

- [ ] **Step 1:** Remove redundant `text/html` from `gzip_types` in `nginx.conf`.
- [ ] **Step 2:** Bind `127.0.0.1:8080:8080` in `docker-compose.yml`.
- [ ] **Step 3:** Exclude `.env*`, `*.pem`, `*.key`, `docs/` in `.dockerignore`; add version/digest pinning comment in `Dockerfile`.
- [ ] **Step 4:** Update `README.md` with PostgreSQL 15+ requirement, `003_codex_hardening.sql`, and Turnstile/Edge Function guidance.

### Task 3: Frontend Hardening (`index.html`)
**Files:**
- Modify: `d:\Edu\nextstep-education\index.html`

- [ ] **Step 1:** Add verified `integrity="sha384-..."` + `crossorigin="anonymous"` to `supabase-js` `<script>`.
- [ ] **Step 2:** Add `fetchAll()` pagination helper for `colleges`, `leads`, `college_crm`, and `lead_crm`; keep `001`/`002`/`003` backward-compatible when `003` hasn't been run yet.
- [ ] **Step 3:** Fix `#finder` & `#apply`: clarify optional 12th % in finder, stop overwriting applicant residence `#ci` with preferred college city, normalize/validate 10–15 phone digits, add `age_group` selector (`Under 18` / `18 or older`) + `Self-declared (v1)` consent display, focus step heading/first field on step change, and guard async `submitLead()` against route changes.
- [ ] **Step 4:** Upgrade modals to native `<dialog>` (`showModal()`/`close()`), auto-close on navigation, restore focus.
- [ ] **Step 5:** Harden Admin CRM: `onAuthStateChange` listener + `signOut()` error handling, distinguish missing CRM tables vs network errors, atomic `save_lead_crm` RPC (with fallback if `003` not applied), `enrolled_college_id` selector, inline status disable/revert/refresh, controlled `STREAMS` checkboxes + `Archive`/`Unarchive` in Colleges, `'Unknown'` for null historical `enrolled_at`, filtered/minimal CSV export + `"Include marks & notes"` opt-in, and formula-safe TSV + CSV escaping without leaking private notes on clipboard copy.

### Task 4: Verification
- [ ] **Step 1:** Check JS syntax with `new Function(...)`.
- [ ] **Step 2:** Test all updated flows (finder/apply age-group & city separation, native `<dialog>` modals, controlled stream checkboxes, filtered CSV + TSV safety, student/college CRM, logout) in the browser on `http://127.0.0.1:8081`.
