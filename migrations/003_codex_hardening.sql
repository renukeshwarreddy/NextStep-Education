-- Migration 003: Codex review security & data-integrity hardening.
-- Does NOT modify schema.sql. Requires PostgreSQL 15+ (Supabase default).
-- Run after schema.sql, 001_enrollments_report.sql, and 002_admin_crm.sql.

-- 1. Colleges: default new rows to inactive, add archived flag, and hide archived from public.
alter table public.colleges
  alter column active set default false;

alter table public.colleges
  add column if not exists archived boolean not null default false;

drop policy if exists "public reads active colleges" on public.colleges;
create policy "public reads active colleges" on public.colleges
  for select to anon, authenticated
  using (active and not archived);

-- 2. Leads: track age group, consent timestamp, notice version, and actual enrolled college.
alter table public.leads
  add column if not exists age_group text
    check (age_group is null or age_group in ('under_18', '18_plus')),
  add column if not exists consent_at timestamptz,
  add column if not exists notice_version text default 'v1',
  add column if not exists enrolled_college_id uuid references public.colleges(id) on delete set null;

create index if not exists idx_leads_enrolled_college_status
  on public.leads (enrolled_college_id, status);

-- 3. Server-side lead insert validation (prevents forged timestamps/status and non-digit phones).
create or replace function public.validate_lead_insert()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  digits text;
begin
  digits := regexp_replace(coalesce(new.phone, ''), '\D', '', 'g');
  if char_length(digits) < 10 or char_length(digits) > 15 then
    raise exception 'Phone number must contain 10 to 15 digits';
  end if;
  new.name := btrim(new.name);
  new.city := btrim(new.city);
  new.status := 'New';
  new.enrolled_at := null;
  new.enrolled_college_id := null;
  new.created_at := now();
  new.consent_at := now();
  new.notice_version := coalesce(nullif(btrim(new.notice_version), ''), 'v1');
  return new;
end;
$$;

drop trigger if exists trg_validate_lead_insert on public.leads;
create trigger trg_validate_lead_insert
  before insert on public.leads
  for each row execute function public.validate_lead_insert();

-- 4. Enforce status <-> enrolled_at consistency even on direct edits to enrolled_at.
create or replace function public.sync_lead_enrolled_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.status = 'Enrolled' then
    if tg_op = 'UPDATE' then
      new.enrolled_at := coalesce(new.enrolled_at, old.enrolled_at, now());
    else
      new.enrolled_at := coalesce(new.enrolled_at, now());
    end if;
  else
    new.enrolled_at := null;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_sync_lead_enrolled_at on public.leads;
create trigger trg_sync_lead_enrolled_at
  before insert or update of status, enrolled_at on public.leads
  for each row execute function public.sync_lead_enrolled_at();

-- 5. Server-side audit timestamps for CRM tables (ignore client clock).
create or replace function public.sync_crm_audit_fields()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at := now();
  if new.verified then
    if tg_op = 'UPDATE' and old.verified then
      new.verified_at := coalesce(old.verified_at, now());
    else
      new.verified_at := now();
    end if;
  else
    new.verified_at := null;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_college_crm_audit on public.college_crm;
create trigger trg_college_crm_audit
  before insert or update on public.college_crm
  for each row execute function public.sync_crm_audit_fields();

drop trigger if exists trg_lead_crm_audit on public.lead_crm;
create trigger trg_lead_crm_audit
  before insert or update on public.lead_crm
  for each row execute function public.sync_crm_audit_fields();

-- 6. Align enrollment summary view with actual enrolled_college_id and include unassigned row.
create or replace view public.college_enrollment_summary
with (security_invoker = true) as
with assigned as (
  select
    c.id as college_id,
    c.name as college_name,
    c.city,
    c.active,
    count(l.id) as total_leads,
    count(l.id) filter (where l.status = 'Enrolled') as enrolled_count,
    max(l.enrolled_at) filter (where l.status = 'Enrolled') as last_enrolled_at
  from public.colleges c
  left join public.leads l
    on coalesce(case when l.status = 'Enrolled' then l.enrolled_college_id else null end, l.college_id) = c.id
  group by c.id, c.name, c.city, c.active
),
unassigned as (
  select
    null::uuid as college_id,
    'No preference / Unassigned'::text as college_name,
    '—'::text as city,
    true as active,
    count(l.id) as total_leads,
    count(l.id) filter (where l.status = 'Enrolled') as enrolled_count,
    max(l.enrolled_at) filter (where l.status = 'Enrolled') as last_enrolled_at
  from public.leads l
  where coalesce(case when l.status = 'Enrolled' then l.enrolled_college_id else null end, l.college_id) is null
  having count(l.id) > 0
)
select * from assigned
union all
select * from unassigned
order by enrolled_count desc, college_name asc;

-- 7. Atomic admin RPC for saving lead status, enrolled college, verification, follow-up & notes.
create or replace function public.save_lead_crm(
  p_lead_id uuid,
  p_status text,
  p_enrolled_college_id uuid,
  p_verified boolean,
  p_follow_up_date date,
  p_notes text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_lead public.leads;
  v_crm public.lead_crm;
begin
  if not public.is_admin() then
    raise exception 'Forbidden: admin access required';
  end if;

  update public.leads
  set
    status = p_status,
    enrolled_college_id = case when p_status = 'Enrolled' then p_enrolled_college_id else null end
  where id = p_lead_id
  returning * into v_lead;

  if not found then
    raise exception 'Lead not found';
  end if;

  insert into public.lead_crm (lead_id, verified, follow_up_date, notes)
  values (p_lead_id, coalesce(p_verified, false), p_follow_up_date, nullif(btrim(p_notes), ''))
  on conflict (lead_id) do update
    set verified = excluded.verified,
        follow_up_date = excluded.follow_up_date,
        notes = excluded.notes
  returning * into v_crm;

  return jsonb_build_object(
    'status', v_lead.status,
    'enrolled_at', v_lead.enrolled_at,
    'enrolled_college_id', v_lead.enrolled_college_id,
    'verified', v_crm.verified,
    'verified_at', v_crm.verified_at,
    'follow_up_date', v_crm.follow_up_date,
    'notes', v_crm.notes,
    'updated_at', v_crm.updated_at
  );
end;
$$;

revoke all on function public.save_lead_crm(uuid, text, uuid, boolean, date, text) from public;
grant execute on function public.save_lead_crm(uuid, text, uuid, boolean, date, text) to authenticated;

-- 8. Explicit least-privilege table grants (retained alongside RLS).
revoke all on public.colleges, public.leads, public.admins, public.college_crm, public.lead_crm from anon, authenticated;
grant select on public.colleges to anon;
grant insert on public.leads to anon;

grant select, insert, update, delete on public.colleges, public.leads, public.college_crm, public.lead_crm to authenticated;
grant select on public.admins to authenticated;
revoke all on public.college_enrollment_summary from anon;
grant select on public.college_enrollment_summary to authenticated;
