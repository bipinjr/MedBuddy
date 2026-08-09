
-- Schedule reminder-cron to run every minute
SELECT cron.schedule(
  'reminder-cron-job',
  '* * * * *',
  $$
  SELECT net.http_post(
    url := 'https://ccnjsyyroqkzcpphfcqg.supabase.co/functions/v1/reminder-cron',
    headers := '{"Content-Type": "application/json", "Authorization": "Bearer sb_publishable_D7vbOhJRVmBOnIsdNEEsuA_CN4ssS9N"}'::jsonb,
    body := concat('{"time": "', now(), '"}')::jsonb
  ) AS request_id;
  $$
);

-- Schedule escalation-check to run every minute
SELECT cron.schedule(
  'escalation-check-job',
  '* * * * *',
  $$
  SELECT net.http_post(
    url := 'https://ccnjsyyroqkzcpphfcqg.supabase.co/functions/v1/escalation-check',
    headers := '{"Content-Type": "application/json", "Authorization": "Bearer sb_publishable_D7vbOhJRVmBOnIsdNEEsuA_CN4ssS9N"}'::jsonb,
    body := concat('{"time": "', now(), '"}')::jsonb
  ) AS request_id;
  $$
);
