-- Index foreign-key columns used by status history joins and user deletion checks.
create index if not exists report_status_history_report_id_idx on public.report_status_history(report_id);
create index if not exists report_status_history_changed_by_idx on public.report_status_history(changed_by);
