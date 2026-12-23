-- Migration 002: Admin-only CRM tables for verifying colleges and student leads.
-- Does NOT modify schema.sql. Run this once in Supabase: SQL Editor > New query > paste > Run.
--
-- Why separate tables?
-- Keeping partner contact details, verification flags, follow-up dates, and internal
-- admin notes in dedicated RLS-protected tables guarantees the public (anon) role can
-- NEVER read internal CRM data via the API.

create table if not exists public.college_crm (
  college_id uuid primary key references public.colleges(id) on delete cascade,
  verified boolean not null default false,
  verified_at timestamptz,
  contact_person text check (contact_person is null or char_length(contact_person) <= 120),
  contact_phone text check (contact_phone is null or char_length(contact_phone) <= 25),
  contact_email text check (contact_email is null or char_length(contact_email) <= 150),
  notes text check (notes is null or char_length(notes) <= 2000),
  updated_at timestamptz not null default now()
);

create table if not exists public.lead_crm (
  lead_id uuid primary key references public.leads(id) on delete cascade,
  verified boolean not null default false,
  verified_at timestamptz,
  follow_up_date date,
  notes text check (notes is null or char_length(notes) <= 2000),
  updated_at timestamptz not null default now()
);

create index if not exists idx_lead_crm_follow_up
  on public.lead_crm (follow_up_date)
  where follow_up_date is not null;

alter table public.college_crm enable row level security;
alter table public.lead_crm    enable row level security;

revoke all on public.college_crm from anon;
revoke all on public.lead_crm    from anon;

drop policy if exists "admins manage college crm" on public.college_crm;
create policy "admins manage college crm" on public.college_crm
  for all to authenticated
  using (public.is_admin())
  with check (public.is_admin());

drop policy if exists "admins manage lead crm" on public.lead_crm;
create policy "admins manage lead crm" on public.lead_crm
  for all to authenticated
  using (public.is_admin())
  with check (public.is_admin());
