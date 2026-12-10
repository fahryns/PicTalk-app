-- ============================================================================
-- PicTalk · 0008 · Push notification webhook
--
-- Every new row in public.notifications is forwarded to the send-push Edge
-- Function through pg_net. The function URL and the shared secret live in
-- Supabase Vault so they never appear in source control:
--
--   select vault.create_secret(
--     'https://<project-ref>.supabase.co/functions/v1/send-push',
--     'push_webhook_url',
--     'PicTalk send-push Edge Function URL'
--   );
--   select vault.create_secret(
--     '<same value as PUSH_WEBHOOK_SECRET>',
--     'push_webhook_secret',
--     'PicTalk send-push webhook shared secret'
--   );
--
-- If either Vault secret is missing the trigger silently skips delivery, so
-- local/preview databases keep working without push configured.
-- ============================================================================

create extension if not exists pg_net with schema extensions;

create or replace function public.notify_push_webhook()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url text;
  v_secret text;
begin
  select decrypted_secret into v_url
  from vault.decrypted_secrets
  where name = 'push_webhook_url'
  limit 1;

  select decrypted_secret into v_secret
  from vault.decrypted_secrets
  where name = 'push_webhook_secret'
  limit 1;

  if v_url is null or v_secret is null then
    return new;
  end if;

  perform net.http_post(
    url := v_url,
    body := jsonb_build_object(
      'type', 'INSERT',
      'table', 'notifications',
      'schema', 'public',
      'record', to_jsonb(new)
    ),
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-webhook-secret', v_secret
    ),
    timeout_milliseconds := 5000
  );

  return new;
end;
$$;

revoke all on function public.notify_push_webhook() from public, anon, authenticated;

drop trigger if exists notifications_push_webhook on public.notifications;
create trigger notifications_push_webhook
after insert on public.notifications
for each row execute function public.notify_push_webhook();
