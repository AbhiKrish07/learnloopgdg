-- NOT APPLIED. Subscriptions written by the billing Edge Function from Stripe webhooks. Users can only read their own row.
create table if not exists public.subscriptions (
  user_id uuid primary key references auth.users(id) on delete cascade,
  stripe_customer text,
  stripe_subscription text,
  status text not null default 'none',
  current_period_end timestamptz,
  updated_at timestamptz not null default now()
);
alter table public.subscriptions enable row level security;
create policy "own subscription" on public.subscriptions for select to authenticated using ((select auth.uid()) = user_id);
-- No insert/update/delete policies: only the service role (the billing function) writes.
