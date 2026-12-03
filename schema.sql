-- CIVORA: Civic Response Network
-- Run this entire script in Supabase Dashboard -> SQL Editor.
-- The browser receives only the Supabase anon/publishable key. Never expose service_role keys.

create extension if not exists pgcrypto with schema extensions;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'citizen' check (role in ('citizen','admin')),
  created_at timestamptz not null default now()
);

create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  report_ref text not null unique,
  tracking_hash text not null check (tracking_hash ~ '^[a-f0-9]{64}$'),
  category text not null check (category in ('Fire / Smoke','Road incident','Medical assistance','Public safety / Other')),
  severity text not null check (severity in ('Critical','High','Moderate','Low')),
  location text not null check (char_length(location) between 4 and 180),
  description text not null check (char_length(description) between 15 and 1800),
  contact_name text check (contact_name is null or char_length(contact_name) <= 100),
  contact_email text check (contact_email is null or char_length(contact_email) <= 180),
  latitude double precision check (latitude is null or latitude between -90 and 90),
  longitude double precision check (longitude is null or longitude between -180 and 180),
  status text not null default 'Received' check (status in ('Received','In Progress','Resolved')),
  created_at timestamptz not null default now(),
  updated_at timestamptz
);

create table if not exists public.report_status_history (
  id bigint generated always as identity primary key,
  report_id uuid not null references public.reports(id) on delete cascade,
  old_status text,
  new_status text not null,
  changed_by uuid references auth.users(id) on delete set null,
  changed_at timestamptz not null default now()
);

create index if not exists reports_created_at_idx on public.reports(created_at desc);
create index if not exists reports_status_idx on public.reports(status);
create index if not exists reports_category_idx on public.reports(category);

create or replace function public.set_report_updated_at()
returns trigger language plpgsql set search_path = pg_catalog, public as $$
begin
  if new.status is distinct from old.status then
    new.updated_at = now();
  end if;
  return new;
end;
$$;

drop trigger if exists reports_updated_at on public.reports;
create trigger reports_updated_at before update on public.reports
for each row execute function public.set_report_updated_at();

create or replace function public.log_report_status_change()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status is distinct from old.status then
    insert into public.report_status_history(report_id,old_status,new_status,changed_by)
    values(new.id,old.status,new.status,auth.uid());
  end if;
  return new;
end;
$$;

drop trigger if exists reports_status_history on public.reports;
create trigger reports_status_history after update on public.reports
for each row execute function public.log_report_status_change();

-- Trigger functions are invoked by PostgreSQL triggers, not by browser clients.
revoke all on function public.set_report_updated_at() from public;
revoke all on function public.log_report_status_change() from public;

alter table public.profiles enable row level security;
alter table public.reports enable row level security;
alter table public.report_status_history enable row level security;

drop policy if exists "Users can read own profile" on public.profiles;
create policy "Users can read own profile" on public.profiles for select to authenticated using (id = (select auth.uid()));

drop policy if exists "Admins can read reports" on public.reports;
create policy "Admins can read reports" on public.reports for select to authenticated
using (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'));

drop policy if exists "Admins can update reports" on public.reports;
create policy "Admins can update reports" on public.reports for update to authenticated
using (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'))
with check (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'));

drop policy if exists "Admins can read report history" on public.report_status_history;
create policy "Admins can read report history" on public.report_status_history for select to authenticated
using (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'));

-- Public submission is performed through this constrained RPC, not direct table access.
create or replace function public.submit_civora_report(
  p_category text,
  p_severity text,
  p_location text,
  p_description text,
  p_contact_name text,
  p_contact_email text,
  p_latitude double precision,
  p_longitude double precision,
  p_tracking_hash text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ref text;
  v_id uuid;
begin
  if p_category not in ('Fire / Smoke','Road incident','Medical assistance','Public safety / Other') then
    raise exception 'Invalid incident category';
  end if;
  if p_severity not in ('Critical','High','Moderate','Low') then
    raise exception 'Invalid priority level';
  end if;
  if p_location is null or char_length(trim(p_location)) < 4 or char_length(p_location) > 180 then
    raise exception 'Please provide a valid incident location';
  end if;
  if p_description is null or char_length(trim(p_description)) < 15 or char_length(p_description) > 1800 then
    raise exception 'Description must contain between 15 and 1,800 characters';
  end if;
  if p_tracking_hash is null or p_tracking_hash !~ '^[a-f0-9]{64}$' then
    raise exception 'Invalid tracking credential';
  end if;
  if p_contact_name is null or char_length(trim(p_contact_name)) < 2 or char_length(trim(p_contact_name)) > 100 then
    raise exception 'Please provide your name (2 to 100 characters)';
  end if;
  if p_contact_email is null or char_length(trim(p_contact_email)) > 180
     or trim(p_contact_email) !~* $email$^[A-Z0-9._%+-]+@[A-Z0-9.-]+\\.[A-Z]{2,}$email$ then
    raise exception 'Please provide a valid email address';
  end if;
  if (p_latitude is null) <> (p_longitude is null) then
    raise exception 'Both map coordinates must be provided together';
  end if;
  if p_latitude is not null and (p_latitude < -90 or p_latitude > 90 or p_longitude < -180 or p_longitude > 180) then
    raise exception 'Invalid map coordinates';
  end if;

  v_ref := 'CIV-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
  insert into public.reports(report_ref,tracking_hash,category,severity,location,description,contact_name,contact_email,latitude,longitude)
  values(v_ref,p_tracking_hash,p_category,p_severity,trim(p_location),trim(p_description),trim(p_contact_name),trim(p_contact_email),p_latitude,p_longitude)
  returning id into v_id;
  return jsonb_build_object('report_ref',v_ref,'id',v_id,'status','Received');
end;
$$;

-- Only the matching tracking hash can retrieve a citizen-facing report summary.
create or replace function public.track_civora_report(p_report_ref text,p_tracking_hash text)
returns jsonb
language sql
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'report_ref',r.report_ref,'category',r.category,'severity',r.severity,
    'location',r.location,'description',r.description,'status',r.status,
    'created_at',r.created_at,'updated_at',r.updated_at
  )
  from public.reports r
  where upper(r.report_ref) = upper(trim(p_report_ref))
    and r.tracking_hash = p_tracking_hash
  limit 1;
$$;

revoke all on function public.submit_civora_report(text,text,text,text,text,text,double precision,double precision,text) from public;
grant execute on function public.submit_civora_report(text,text,text,text,text,text,double precision,double precision,text) to anon;
revoke execute on function public.submit_civora_report(text,text,text,text,text,text,double precision,double precision,text) from authenticated;
revoke all on function public.track_civora_report(text,text) from public;
grant execute on function public.track_civora_report(text,text) to anon;
revoke execute on function public.track_civora_report(text,text) from authenticated;

-- The two public SECURITY DEFINER RPCs above are intentionally callable by anon only.
-- Submission must insert despite RLS; tracking returns data only when the private token hash matches.

-- Ensure reports appear in Supabase Realtime (safe to run repeatedly).
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'reports'
  ) then
    alter publication supabase_realtime add table public.reports;
  end if;
end $$;

-- IMPORTANT: create the first administrator in Supabase Auth, then run:
-- insert into public.profiles (id, role)
-- select id, 'admin' from auth.users where email = 'YOUR_ADMIN_EMAIL';
-- Never expose your service_role key in the frontend or repository.
 then
    raise exception 'Please provide a valid email address';
  end if;
  if (p_latitude is null) <> (p_longitude is null) then
    raise exception 'Both map coordinates must be provided together';
  end if;
  if p_latitude is not null and (p_latitude < -90 or p_latitude > 90 or p_longitude < -180 or p_longitude > 180) then
    raise exception 'Invalid map coordinates';
  end if;

  v_ref := 'CIV-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
  insert into public.reports(report_ref,tracking_hash,category,severity,location,description,contact_name,contact_email,latitude,longitude)
  values(v_ref,p_tracking_hash,p_category,p_severity,trim(p_location),trim(p_description),nullif(trim(p_contact_name),''),nullif(trim(p_contact_email),''),p_latitude,p_longitude)
  returning id into v_id;
  return jsonb_build_object('report_ref',v_ref,'id',v_id,'status','Received');
end;
$$;

-- Only the matching tracking hash can retrieve a citizen-facing report summary.
create or replace function public.track_civora_report(p_report_ref text,p_tracking_hash text)
returns jsonb
language sql
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'report_ref',r.report_ref,'category',r.category,'severity',r.severity,
    'location',r.location,'description',r.description,'status',r.status,
    'created_at',r.created_at,'updated_at',r.updated_at
  )
  from public.reports r
  where upper(r.report_ref) = upper(trim(p_report_ref))
    and r.tracking_hash = p_tracking_hash
  limit 1;
$$;

revoke all on function public.submit_civora_report(text,text,text,text,text,text,double precision,double precision,text) from public;
grant execute on function public.submit_civora_report(text,text,text,text,text,text,double precision,double precision,text) to anon;
revoke execute on function public.submit_civora_report(text,text,text,text,text,text,double precision,double precision,text) from authenticated;
revoke all on function public.track_civora_report(text,text) from public;
grant execute on function public.track_civora_report(text,text) to anon;
revoke execute on function public.track_civora_report(text,text) from authenticated;

-- The two public SECURITY DEFINER RPCs above are intentionally callable by anon only.
-- Submission must insert despite RLS; tracking returns data only when the private token hash matches.

-- Ensure reports appear in Supabase Realtime (safe to run repeatedly).
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'reports'
  ) then
    alter publication supabase_realtime add table public.reports;
  end if;
end $$;

-- IMPORTANT: create the first administrator in Supabase Auth, then run:
-- insert into public.profiles (id, role)
-- select id, 'admin' from auth.users where email = 'YOUR_ADMIN_EMAIL';
-- Never expose your service_role key in the frontend or repository.
