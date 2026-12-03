-- SafeCity migration: require reporter name and email for all new incident reports.
-- Run once in Supabase Dashboard -> SQL Editor.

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
