-- Migration 16: bảng khóa máy chủ (khóa VAPID do Edge Function push-remind tự tạo lần đầu; cron_secret sinh ngẫu nhiên trong DB)
create table if not exists app_secrets (k text primary key, v text not null);
alter table app_secrets enable row level security;
revoke all on app_secrets from public, anon, authenticated;
grant select, insert, update on app_secrets to service_role;
insert into app_secrets values ('cron_secret', encode(extensions.gen_random_bytes(24), 'hex')) on conflict (k) do nothing;
create extension if not exists pg_net;
create extension if not exists pg_cron;
-- Migration 17: lịch gửi nhắc việc 5 phút/lần
select cron.schedule('quatar-push-remind', '*/5 * * * *', $$
  select net.http_post(
    url := 'https://qfjarxoymmabropgscek.supabase.co/functions/v1/push-remind',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-cron-secret', (select v from public.app_secrets where k = 'cron_secret')),
    body := '{"action":"run"}'::jsonb)
$$);
