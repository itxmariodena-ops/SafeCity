-- Grant the minimum table privileges required by the admin console.
-- Row-level security policies continue to restrict reports/history to admins
-- and profiles to the signed-in user's own row.
grant select on table public.profiles to authenticated;
grant select, update on table public.reports to authenticated;
grant select on table public.report_status_history to authenticated;
