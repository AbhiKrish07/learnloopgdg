-- One JSON document per user (notebooks, progress, course). Last write wins by updated_at.
create table if not exists public.user_data (
  user_id uuid primary key references auth.users(id) on delete cascade,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);
alter table public.user_data enable row level security;
create policy "own data select" on public.user_data for select to authenticated using ((select auth.uid()) = user_id);
create policy "own data insert" on public.user_data for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "own data update" on public.user_data for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "own data delete" on public.user_data for delete to authenticated using ((select auth.uid()) = user_id);

-- AI requests per user per day. Written only by the edge function (service role); users may read their own.
create table if not exists public.ai_usage (
  user_id uuid not null references auth.users(id) on delete cascade,
  day date not null default current_date,
  calls integer not null default 0,
  primary key (user_id, day)
);
alter table public.ai_usage enable row level security;
create policy "own usage select" on public.ai_usage for select to authenticated using ((select auth.uid()) = user_id);

-- Atomic increment that refuses past the cap (-1 = cap reached). Service role only.
create or replace function public.take_ai_call(p_user uuid, p_cap integer)
returns integer language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  insert into public.ai_usage(user_id, day, calls) values (p_user, current_date, 1)
  on conflict (user_id, day) do update set calls = public.ai_usage.calls + 1
  where public.ai_usage.calls < p_cap
  returning calls into n;
  return coalesce(n, -1);
end $$;
revoke all on function public.take_ai_call(uuid, integer) from public, anon, authenticated;
grant execute on function public.take_ai_call(uuid, integer) to service_role;
