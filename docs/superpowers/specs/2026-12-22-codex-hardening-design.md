# NextStep Education — Codex Review Hardening Design

**Date:** 2026-12-22  
**Approach:** 1 (Keep single-file `index.html`, add `migrations/003_codex_hardening.sql`, harden `nginx.conf`, `Dockerfile`, `docker-compose.yml`, `.dockerignore`, and `README.md`)

## Intent & Constraints
Address Codex's High, Medium, and Low review findings before real student data is collected, while:
- Keeping the frontend as a single vanilla HTML/CSS/JS file (`index.html`) with no framework or build step.
- Leaving `schema.sql` untouched (all database changes live in `migrations/003_codex_hardening.sql`).
- Adding no paid services; live external rate-limiting/Turnstile stays deferred until Supabase/Cloudflare are connected.

## Approaches Considered
1. **Single-file hardening (Chosen):** Fixes H2–H5, M2–M13, L2–L8, and the database half of H1 + SRI for `supabase-js` in `index.html`. Keeps single-file simplicity; defers removing `'unsafe-inline'` and external Edge/Worker rate limiting.
2. **Split `app.js` + strict CSP + Turnstile/Edge submission template:** Would remove `'unsafe-inline'` and scaffold an external submission endpoint, at the cost of leaving the single-file setup and requiring deployment wiring.

## Design by Layer

### 1. Database (`migrations/003_codex_hardening.sql`)
- **Explicit privileges (`M10`):** Revoke broad defaults and grant minimal required privileges to `anon` (read `colleges`, insert `leads`) and `authenticated` (RLS-gated `colleges`, `leads`, `admins`, `college_crm`, `lead_crm`, `college_enrollment_summary`).
- **Lead validation & timestamps (`H1`, `H2`, `M3`, `L5`, `L6`):**
  - Add `age_group text` (`'under_18' | '18_plus'`), `consent_at timestamptz`, `notice_version text`, and `enrolled_college_id uuid references public.colleges(id) on delete set null` (`M9`).
  - Add a `BEFORE INSERT` trigger on `public.leads` that forces server-side `created_at = now()`, `status = 'New'`, `consent_at = now()`, validates digit count (10–15 digits after stripping formatting), and rejects invalid `age_group`/consent combinations.
  - Tighten `trg_sync_lead_enrolled_at` so `enrolled_at` cannot be set unless `status = 'Enrolled'`, and add server-side `updated_at` / `verified_at` triggers on `college_crm` and `lead_crm` (`L6`).
  - Stop backfilling unknown historical `enrolled_at` dates with `created_at` (`M8`); show `'Unknown'` in UI when `enrolled_at` is null.
- **College publication & archiving (`H4`, `M9`):**
  - Default `colleges.active` to `false` for new rows and add `archived boolean not null default false`.
  - Update `college_enrollment_summary` view to group by `coalesce(l.enrolled_college_id, l.college_id)` and include an unassigned row (`M8`, `M9`) for PostgreSQL 15+.
- **Atomic Admin CRM save (`M5`):** Add `public.save_lead_crm(...)` (`security definer` checking `public.is_admin()`) to update `leads.status`, `leads.enrolled_college_id`, and `lead_crm` in one transaction.

### 2. Frontend (`index.html`)
- **SRI (`M1`):** Add `integrity` and `crossorigin="anonymous"` to the pinned `@supabase/supabase-js@2.45.4` `<script>` tag.
- **Pagination (`H3`):** Fetch `colleges`, `leads`, and CRM tables in deterministic `.range()` pages so reports and exports never silently truncate at 1,000 rows.
- **Honest finder & consent (`H2`, `M13`):**
  - Clarify in `#finder` that the 12th % slider is optional counselling context (not used to filter/score colleges).
  - Do **not** copy `#finder`'s preferred college city into the applicant's residence `#ci` field; keep them distinct (`pf.collegeCity` vs applicant city).
  - Add an age-category selector (`Under 18` / `18 or older`) in `#apply` Step 3, require explicit parent/guardian agreement wording when `Under 18` is chosen, and label consent in CRM as `Self-declared (v1)`.
- **PII & spreadsheet safety (`H5`, `M2`):**
  - Respect active search/status/verification filters in CSV export, default to minimal columns (exclude marks and internal notes unless an explicit `"Include marks & notes"` checkbox is ticked), and exclude internal notes from clipboard copy actions.
  - Sanitize both CSV and TSV clipboard cells against leading `=`, `+`, `-`, `@`, tab, and carriage return characters (`M2`).
- **Session & error resilience (`M4`, `M6`, `M7`, `L4`):**
  - Subscribe to `sb.auth.onAuthStateChange` to clear `leads`, CRM maps, and open modals immediately on sign-out or session loss, and handle `signOut()` errors.
  - Distinguish missing CRM migration (`42P01` / schema-cache missing table) from network/permission errors (`M4`); never fake-save unsaved CRM state.
  - Disable inline status `<select>` during update, revert to previous value on error, and re-run `fillLeads()` after update (`M6`).
  - Guard `submitLead()` with a route/mount check so navigating away mid-request doesn't throw (`L4`).
- **Accessibility & UX (`M11`, `L2`, `L3`):**
  - Replace custom `.modal` `<div>` overlays with native `<dialog>` (`showModal()` / `close()`), closing on navigation and restoring focus to the opener.
  - Move focus to the step heading/first input when advancing/going back in `#apply` (`L3`).
  - Replace the free-text `Streams (comma separated)` input in Admin Colleges with checkboxes from `STREAMS` (`L2`), and add **Archive / Unarchive** alongside `Active`/`Hidden`.
  - Allow choosing `Enrolled college` (`enrolled_college_id`) separately from `Preferred college` in Student CRM (`M9`).

### 3. Hosting & Docs (`nginx.conf`, `Dockerfile`, `docker-compose.yml`, `.dockerignore`, `README.md`)
- `nginx.conf`: Remove redundant `text/html` from `gzip_types` (`L8`).
- `docker-compose.yml`: Bind `127.0.0.1:8080:8080` so production sits behind the host TLS proxy (`M12`).
- `.dockerignore`: Exclude `.env*`, `*.pem`, `*.key`, and `docs/` (`L7`).
- `Dockerfile`: Pin `nginxinc/nginx-unprivileged:1.27-alpine` with a clear digest/pin note (`L7`).
- `README.md`: Document PostgreSQL 15+ requirement for `security_invoker = true`, `003_codex_hardening.sql`, and recommended Cloudflare Turnstile / Edge Function rate limiting once connected.
