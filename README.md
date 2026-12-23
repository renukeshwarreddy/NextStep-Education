# NextStep Education

Single-file web app (`index.html`) for a free college admissions consultancy in India, backed by Supabase and hosted as a static site on Vercel.

## Files

- `index.html` — complete frontend (student pages, finder, compare tiles & modal, 3-step counselling form with college selection tiles, contact section, floating WhatsApp button, Admin CRM & Enrollments by college report)
- `schema.sql` — initial Supabase schema and sample partner colleges (do not edit)
- `migrations/001_enrollments_report.sql` — adds `enrolled_at`, an index on `(college_id, status)`, and a RLS-respecting `college_enrollment_summary` view (requires PostgreSQL 15+)
- `migrations/002_admin_crm.sql` — admin-only CRM tables (`college_crm`, `lead_crm`) for verification status, partner contacts, follow-up dates, and internal notes (never readable by `anon`)
- `migrations/003_codex_hardening.sql` — security & data-integrity hardening (server-side lead validation trigger, `age_group`/`consent_at`/`enrolled_college_id`/`archived`, atomic `save_lead_crm()` RPC, server-side audit timestamps, explicit `GRANT`/`REVOKE`)
- `vercel.json` — static Vercel configuration (`framework: null`, `outputDirectory: "."`) with security headers and Content-Security-Policy

## Before Going Live

1. Open `index.html` and update the `CONFIG` object at the top of the `<script>` tag:
   - `whatsappNumber` (country code + digits only, e.g. `9198XXXXXXXX`)
   - `phoneDisplay`
   - `email`
   - `hours`
   - Set `isPlaceholderContact: false` so the placeholder notice disappears.
2. Never put the Supabase `service_role` key in `index.html`. Use only the publishable / `anon` key.
3. If you change `supabaseUrl`, also update `connect-src` in `vercel.json`.

## Supabase Setup

1. Create or resume your Supabase project (**PostgreSQL 15+** required for `security_invoker = true`).
2. Run `schema.sql` once in **SQL Editor > New query** (fresh database only; do not re-run).
3. Run `migrations/001_enrollments_report.sql`.
4. Run `migrations/002_admin_crm.sql`.
5. Run `migrations/003_codex_hardening.sql`.
6. Create an admin user in **Authentication > Users > Add user**.
7. Grant admin access in SQL Editor:
   ```sql
   insert into public.admins (user_id)
   select id from auth.users where email = 'you@example.com';
   ```
8. Replace the 6 fictional sample colleges from **Admin > Colleges CRM** (and mark real partners **Active** once verified).

## Deploy on Vercel

1. Connect the GitHub repository (`renukeshwarreddy/NextStep-Education`) in Vercel.
2. `vercel.json` configures **Framework Preset: Other** and **Output Directory: `.`** with security headers and CSP automatically—no Docker or build step needed.
3. In Supabase **Authentication > URL Configuration**, set **Site URL** to your Vercel domain.

## Local Preview

Serve the folder with any static server (for example `npx serve .` or `python -m http.server 8080`) and open `http://localhost:8080`.
