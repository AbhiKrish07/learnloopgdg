-- A shared notebook is a read-only snapshot with an unguessable id. Anyone who has the id (the "share code") can open a copy;
-- only the owner can list, update or delete their snapshots. Nobody can list other people's snapshots.
create table if not exists public.shared_notebooks (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null references auth.users(id) on delete cascade default auth.uid(),
  title text not null default '',
  data jsonb not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint shared_notebooks_size check (octet_length(data::text) <= 3000000)
);
alter table public.shared_notebooks enable row level security;
create policy "own shares select" on public.shared_notebooks for select to authenticated using ((select auth.uid()) = owner);
create policy "own shares insert" on public.shared_notebooks for insert to authenticated with check ((select auth.uid()) = owner);
create policy "own shares update" on public.shared_notebooks for update to authenticated using ((select auth.uid()) = owner) with check ((select auth.uid()) = owner);
create policy "own shares delete" on public.shared_notebooks for delete to authenticated using ((select auth.uid()) = owner);
create index if not exists shared_notebooks_owner_idx on public.shared_notebooks(owner);

-- Opening a share: returns the snapshot for one exact id, or nothing. Does not reveal the owner.
create or replace function public.get_shared_notebook(p_id uuid)
returns jsonb language sql security definer set search_path = public stable as $$
  select jsonb_build_object('title', title, 'data', data) from public.shared_notebooks where id = p_id;
$$;
revoke all on function public.get_shared_notebook(uuid) from public;
grant execute on function public.get_shared_notebook(uuid) to anon, authenticated;
