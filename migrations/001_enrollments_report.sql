-- Migration 001: Support for "Enrollments by college" admin report.
-- Does NOT modify schema.sql. Run this once in Supabase: SQL Editor > New query > paste > Run.
-- Note: The frontend Enrollments report works both before and after running this migration.

-- 1. Track when a lead transitions to 'Enrolled' (nullable for backward compatibility).
alter table public.leads
  add column if not exists enrolled_at timestamptz;

-- Backfill existing enrolled leads with created_at if enrolled_at is null.
update public.leads
set enrolled_at = created_at
where status = 'Enrolled' and enrolled_at is null;

-- Keep enrolled_at in sync automatically whenever a lead is inserted or its status changes.
create or replace function public.sync_lead_enrolled_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.status = 'Enrolled' and (tg_op = 'INSERT' or old.status is distinct from 'Enrolled') then
    new.enrolled_at := coalesce(new.enrolled_at, now());
  elsif new.status <> 'Enrolled' then
    new.enrolled_at := null;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_sync_lead_enrolled_at on public.leads;
create trigger trg_sync_lead_enrolled_at
  before insert or update of status on public.leads
  for each row execute function public.sync_lead_enrolled_at();

-- 2. Index to keep college enrollment counts fast as leads grow.
create index if not exists idx_leads_college_status
  on public.leads (college_id, status);

-- 3. Read-only view for SQL/API reporting. Uses security_invoker so RLS on
--    colleges and leads stays strictly enforced (only admins see lead counts).
create or replace view public.college_enrollment_summary
with (security_invoker = true) as
select
  c.id as college_id,
  c.name as college_name,
  c.city,
  c.active,
  count(l.id) filter (where l.status is not null) as total_leads,
  count(l.id) filter (where l.status = 'Enrolled') as enrolled_count,
  max(l.enrolled_at) filter (where l.status = 'Enrolled') as last_enrolled_at
from public.colleges c
left join public.leads l on l.college_id = c.id
group by c.id, c.name, c.city, c.active
order by enrolled_count desc, c.name asc;

revoke all on public.college_enrollment_summary from anon;
grant select on public.college_enrollment_summary to authenticated;
