-- EduPath schema. Run this once in Supabase: SQL Editor > New query > paste > Run.

create table public.colleges (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  city text not null,
  type text default 'Private',
  streams text[] not null default '{}',
  fees text,
  approval text,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.leads (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 100),
  phone text not null check (char_length(phone) between 10 and 15),
  email text check (email is null or char_length(email) <= 150),
  city text not null check (char_length(city) <= 80),
  board text check (board is null or char_length(board) <= 80),
  percent numeric(5,2) not null check (percent between 0 and 100),
  stream text not null check (char_length(stream) <= 40),
  college_id uuid references public.colleges(id) on delete set null,
  consent boolean not null check (consent = true),
  status text not null default 'New'
    check (status in ('New','Contacted','Counselled','Enrolled','Not interested')),
  created_at timestamptz not null default now()
);

-- Only users listed here count as admins.
create table public.admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);

create or replace function public.is_admin() returns boolean
language sql security definer set search_path = public stable
as $$ select exists (select 1 from public.admins where user_id = auth.uid()) $$;

alter table public.colleges enable row level security;
alter table public.leads    enable row level security;
alter table public.admins   enable row level security;

-- Colleges: the public can read active ones; admins can do everything.
create policy "public reads active colleges" on public.colleges
  for select to anon, authenticated using (active);
create policy "admins manage colleges" on public.colleges
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- Leads: anyone can submit, but only admins can read, change or delete.
create policy "anyone submits a lead" on public.leads
  for insert to anon, authenticated with check (status = 'New' and consent = true);
create policy "admins manage leads" on public.leads
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- Admins: a signed-in user can only see their own row (used to check admin status).
create policy "read own admin row" on public.admins
  for select to authenticated using (user_id = auth.uid());

-- Sample colleges (fictional). Replace with your real partners from the Admin > Colleges tab.
insert into public.colleges (name, city, type, streams, fees, approval) values
('Northfield Institute of Technology','Pune','Private','{Engineering}','₹1.2–1.8 L / year','AICTE approved'),
('Lakeview Medical & Nursing College','Bengaluru','Private','{Medical}','₹2.5–6 L / year','NMC / INC recognised'),
('Crestwood College of Commerce','Hyderabad','Private','{Commerce}','₹60–90 K / year','UGC recognised'),
('Riverside University of Arts','Delhi','State University','{"Arts & Humanities",Science}','₹25–45 K / year','UGC recognised'),
('Meridian School of Law','Mumbai','Private','{Law}','₹1.5–2.5 L / year','BCI approved'),
('Atlas Institute of Design','Ahmedabad','Private','{Design}','₹1.8–3 L / year','UGC recognised');

-- AFTER creating your admin user (Authentication > Users > Add user), run this with your email:
-- insert into public.admins (user_id) select id from auth.users where email = 'you@example.com';
