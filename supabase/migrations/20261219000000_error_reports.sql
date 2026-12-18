-- Crash and error reports from the app. Signed-in users can add reports for themselves and nothing else:
-- there is no select, update or delete policy, so a user cannot read anyone's reports (their own included).
-- The project owner reads them in the dashboard (Table editor, or the service role). Text sizes are capped, and a user
-- can add at most 100 reports a day, so a crash loop cannot fill the database.
create table if not exists public.error_reports (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  occurred_at timestamptz,
  kind text not null check (char_length(kind) <= 40),
  message text not null check (char_length(message) <= 600),
  stack text not null default '' check (char_length(stack) <= 1500),
  count integer not null default 1 check (count between 1 and 1000),
  app_version text not null default '' check (char_length(app_version) <= 40),
  platform text not null default '' check (char_length(platform) <= 40)
);
alter table public.error_reports enable row level security;
create policy "add own reports" on public.error_reports for insert to authenticated with check ((select auth.uid()) = user_id);
create index if not exists error_reports_user_day_idx on public.error_reports(user_id, created_at);
create index if not exists error_reports_created_idx on public.error_reports(created_at desc);

create or replace function public.limit_error_reports() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from public.error_reports where user_id = new.user_id and created_at > now() - interval '1 day') >= 100 then
    raise exception 'Too many error reports today' using errcode = 'P0001';
  end if;
  return new;
end $$;
revoke all on function public.limit_error_reports() from public, anon, authenticated;
create trigger limit_error_reports_trg before insert on public.error_reports for each row execute function public.limit_error_reports();
