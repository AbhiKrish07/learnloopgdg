-- Shares can expire and can allow comments. Revoking a share still means deleting it, which also deletes its comments.
alter table public.shared_notebooks add column if not exists expires_at timestamptz;
alter table public.shared_notebooks add column if not exists allow_comments boolean not null default false;

-- An expired share opens as nothing, exactly like a code that never existed.
create or replace function public.get_shared_notebook(p_id uuid)
returns jsonb language sql security definer set search_path = public stable as $$
  select jsonb_build_object('title', title, 'data', data, 'allow_comments', allow_comments)
  from public.shared_notebooks where id = p_id and (expires_at is null or expires_at > now());
$$;
revoke all on function public.get_shared_notebook(uuid) from public;
grant execute on function public.get_shared_notebook(uuid) to anon, authenticated;

create table if not exists public.share_comments (
  id uuid primary key default gen_random_uuid(),
  share_id uuid not null references public.shared_notebooks(id) on delete cascade,
  author text not null default '',
  body text not null,
  created_at timestamptz not null default now(),
  constraint share_comments_author_len check (char_length(author) <= 40),
  constraint share_comments_body_len check (char_length(body) between 1 and 500)
);
create index if not exists share_comments_share_idx on public.share_comments(share_id, created_at);
alter table public.share_comments enable row level security;
-- Only the owner of the share can read or delete its comments. Nobody inserts directly: they go through add_share_comment.
create policy "owner reads comments" on public.share_comments for select to authenticated
  using (exists (select 1 from public.shared_notebooks s where s.id = share_id and s.owner = (select auth.uid())));
create policy "owner deletes comments" on public.share_comments for delete to authenticated
  using (exists (select 1 from public.shared_notebooks s where s.id = share_id and s.owner = (select auth.uid())));

-- Anyone holding the code may leave a comment, only while the share is live and allows comments; at most 50 per share per day.
create or replace function public.add_share_comment(p_id uuid, p_author text, p_body text)
returns boolean language plpgsql security definer set search_path = public as $$
declare ok boolean; n int;
begin
  select (allow_comments and (expires_at is null or expires_at > now())) into ok from shared_notebooks where id = p_id;
  if ok is not true then return false; end if;
  if p_body is null or char_length(trim(p_body)) = 0 or char_length(p_body) > 500 then return false; end if;
  select count(*) into n from share_comments where share_id = p_id and created_at > now() - interval '1 day';
  if n >= 50 then return false; end if;
  insert into share_comments(share_id, author, body) values (p_id, left(coalesce(p_author, ''), 40), trim(p_body));
  return true;
end $$;
revoke all on function public.add_share_comment(uuid, text, text) from public;
grant execute on function public.add_share_comment(uuid, text, text) to anon, authenticated;
