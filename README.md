# NextStep Education

Single-file web app (`index.html`) for a free college admissions consultancy in India, backed by Supabase and served by `nginx-unprivileged` in Docker.

## Files

- `index.html` — complete frontend (student pages, finder, compare modal, 3-step counselling form, contact section, floating WhatsApp button, admin dashboard & Enrollments by college report)
- `schema.sql` — initial Supabase schema and sample partner colleges (do not edit)
- `migrations/001_enrollments_report.sql` — adds `enrolled_at`, an index on `(college_id, status)`, and a RLS-respecting `college_enrollment_summary` view (requires PostgreSQL 15+)
- `migrations/002_admin_crm.sql` — admin-only CRM tables (`college_crm`, `lead_crm`) for verification status, partner contacts, follow-up dates, and internal notes (never readable by `anon`)
- `migrations/003_codex_hardening.sql` — security & data-integrity hardening (server-side lead validation trigger, `age_group`/`consent_at`/`enrolled_college_id`/`archived`, atomic `save_lead_crm()` RPC, server-side audit timestamps, explicit `GRANT`/`REVOKE`)
- `Dockerfile`, `nginx.conf`, `docker-compose.yml`, `.dockerignore` — non-root nginx container on port `8080` with security headers and CSP

## Before Going Live

1. Open `index.html` and update the `CONFIG` object at the top of the `<script>` tag:
   - `whatsappNumber` (country code + digits only, e.g. `9198XXXXXXXX`)
   - `phoneDisplay`
   - `email`
   - `hours`
   - Set `isPlaceholderContact: false` so the placeholder notice disappears.
2. Never put the Supabase `service_role` key in `index.html`. Use only the publishable / `anon` key.
3. If you change `supabaseUrl`, also update `connect-src` in `nginx.conf`.

## Supabase Setup

1. Create or resume your Supabase project (**PostgreSQL 15+** required for `security_invoker = true`).
2. Run `schema.sql` once in **SQL Editor > New query** (fresh database only; do not re-run).
3. Run `migrations/001_enrollments_report.sql`.
4. Run `migrations/002_admin_crm.sql`.
5. Run `migrations/003_codex_hardening.sql` (adds server-side validation, `age_group`, `enrolled_college_id`, `archived`, atomic `save_lead_crm()` RPC, and explicit least-privilege grants).
6. Create an admin user in **Authentication > Users > Add user**.
7. Grant admin access in SQL Editor:
   ```sql
   insert into public.admins (user_id)
   select id from auth.users where email = 'you@example.com';
   ```
8. Replace the 6 fictional sample colleges from **Admin > Colleges CRM** (and mark real partners **Active** once verified).

## Run Locally with Docker

```bash
docker compose up --build
```

Open http://localhost:8080. Health check: http://localhost:8080/healthz.

Validate the nginx config inside the container:

```bash
docker compose exec web nginx -t
```

## Deploy Notes

- `docker-compose.yml` binds `127.0.0.1:8080:8080` so production traffic goes through your TLS-terminating reverse proxy (Caddy, Nginx, Cloudflare, etc.) with `Strict-Transport-Security` (HSTS) enabled.
- The container runs as non-root (`nginx-unprivileged`) on port `8080` with `no-new-privileges:true` and `cap_drop: [ALL]`.
- Keep all `add_header` directives at the `server` block level in `nginx.conf` so child `location` blocks inherit them.
- `script-src` includes `'unsafe-inline'` because the app is delivered as one static HTML file. For stricter CSP without `'unsafe-inline'`, split JavaScript into an external file.
- **Public spam & rate limiting:** Direct `anon` inserts into `leads` are validated by `trg_validate_lead_insert`, but for production bot protection and IP rate limiting, route form submissions through a **Supabase Edge Function** or **Cloudflare Worker + Turnstile** once connected.
