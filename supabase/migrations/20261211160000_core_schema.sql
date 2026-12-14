-- OpenQuran Habit — core backend schema (Supabase / Postgres)
-- Clean-room, open source. Accounts are OPTIONAL: the app is fully
-- usable local-first with no account and no backend configured.
-- Leaderboards are private to circles by default (no global board).
--
-- Apply with:  supabase db push
-- or paste this file into the Supabase Dashboard SQL editor and run it.
-- Idempotent where sensible (safe to re-run during setup).

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

create table if not exists public.profiles (
  id           uuid primary key references auth.users (id) on delete cascade,
  display_name text not null default 'Reader'
                 check (char_length(display_name) between 1 and 60),
  avatar_url   text check (avatar_url is null or char_length(avatar_url) <= 500),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

-- One row per user per day: the synced habit stats.
-- Client-reported stats are trust-based (a determined user can lie about
-- their own numbers); CHECK constraints only reject absurd values.
create table if not exists public.reading_days (
  user_id    uuid not null references auth.users (id) on delete cascade,
  day        date not null,
  verses     int  not null default 0 check (verses between 0 and 6236),
  seconds    int  not null default 0 check (seconds between 0 and 86400),
  hasanat    int  not null default 0 check (hasanat between 0 and 10000000),
  pages      int  not null default 0 check (pages between 0 and 604),
  goal       int  not null default 10 check (goal between 1 and 1000),
  updated_at timestamptz not null default now(),
  primary key (user_id, day)
);

create table if not exists public.circles (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (char_length(name) between 1 and 80),
  owner_id    uuid not null references auth.users (id) on delete cascade,
  -- Unguessable invite code; share it only with people you want in.
  invite_code text not null unique
                default replace(gen_random_uuid()::text, '-', ''),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table if not exists public.circle_members (
  circle_id uuid not null references public.circles (id) on delete cascade,
  user_id   uuid not null references auth.users (id) on delete cascade,
  role      text not null default 'member' check (role in ('owner', 'member')),
  joined_at timestamptz not null default now(),
  primary key (circle_id, user_id)
);

create table if not exists public.challenge_enrollments (
  user_id      uuid not null references auth.users (id) on delete cascade,
  challenge_id text not null check (char_length(challenge_id) between 1 and 80),
  started_on   date not null default current_date,
  ramadan      boolean not null default false,
  primary key (user_id, challenge_id)
);

create table if not exists public.gem_likes (
  user_id    uuid not null references auth.users (id) on delete cascade,
  gem_id     text not null check (char_length(gem_id) between 1 and 80),
  created_at timestamptz not null default now(),
  primary key (user_id, gem_id)
);

create table if not exists public.gem_comments (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users (id) on delete cascade,
  gem_id     text not null check (char_length(gem_id) between 1 and 80),
  body       text not null check (char_length(body) between 1 and 1000),
  -- Moderation: set true (Dashboard / SQL) to hide without deleting.
  is_hidden  boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.reports (
  id          uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references auth.users (id) on delete cascade,
  comment_id  uuid not null references public.gem_comments (id) on delete cascade,
  reason      text not null default '' check (char_length(reason) <= 500),
  created_at  timestamptz not null default now(),
  unique (reporter_id, comment_id)
);

create index if not exists reading_days_user_day_idx
  on public.reading_days (user_id, day desc);
create index if not exists circle_members_user_idx
  on public.circle_members (user_id);
create index if not exists circles_owner_idx
  on public.circles (owner_id);
create index if not exists gem_comments_gem_created_idx
  on public.gem_comments (gem_id, created_at desc);
create index if not exists gem_likes_gem_idx
  on public.gem_likes (gem_id);
create index if not exists reports_comment_idx
  on public.reports (comment_id);

-- ---------------------------------------------------------------------------
-- Helpers (SECURITY DEFINER so RLS policies do not recurse)
-- ---------------------------------------------------------------------------

create or replace function public.is_circle_member(p_circle_id uuid, p_user_id uuid)
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1 from public.circle_members
    where circle_id = p_circle_id and user_id = p_user_id
  );
$$;

create or replace function public.shares_circle_with(p_other uuid)
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1
    from public.circle_members mine
    join public.circle_members theirs
      on theirs.circle_id = mine.circle_id
    where mine.user_id = auth.uid()
      and theirs.user_id = p_other
  );
$$;

create or replace function public.touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists profiles_touch on public.profiles;
create trigger profiles_touch before update on public.profiles
  for each row execute function public.touch_updated_at();

drop trigger if exists reading_days_touch on public.reading_days;
create trigger reading_days_touch before update on public.reading_days
  for each row execute function public.touch_updated_at();

drop trigger if exists circles_touch on public.circles;
create trigger circles_touch before update on public.circles
  for each row execute function public.touch_updated_at();

-- Auto-create a profile when a user signs up.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, display_name)
  values (
    new.id,
    coalesce(
      nullif(new.raw_user_meta_data ->> 'display_name', ''),
      split_part(new.email, '@', 1),
      'Reader'
    )
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- Row Level Security — least privilege on every table
-- ---------------------------------------------------------------------------

alter table public.profiles enable row level security;
alter table public.reading_days enable row level security;
alter table public.circles enable row level security;
alter table public.circle_members enable row level security;
alter table public.challenge_enrollments enable row level security;
alter table public.gem_likes enable row level security;
alter table public.gem_comments enable row level security;
alter table public.reports enable row level security;

-- profiles: self full access; circle co-members may read (for leaderboards)
drop policy if exists profiles_select on public.profiles;
create policy profiles_select on public.profiles
  for select to authenticated
  using (id = auth.uid() or public.shares_circle_with(id));

drop policy if exists profiles_insert on public.profiles;
create policy profiles_insert on public.profiles
  for insert to authenticated
  with check (id = auth.uid());

drop policy if exists profiles_update on public.profiles;
create policy profiles_update on public.profiles
  for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

drop policy if exists profiles_delete on public.profiles;
create policy profiles_delete on public.profiles
  for delete to authenticated
  using (id = auth.uid());

-- reading_days: own rows only (leaderboards go through the RPC below)
drop policy if exists reading_days_all_own on public.reading_days;
create policy reading_days_all_own on public.reading_days
  for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- circles: members read; authenticated create (as owner); owner updates/deletes.
-- Note: invite_code is visible to members (they can re-share it). Non-members
-- cannot read the row at all; joining happens via join_circle_by_code().
drop policy if exists circles_select on public.circles;
create policy circles_select on public.circles
  for select to authenticated
  using (public.is_circle_member(id, auth.uid()));

drop policy if exists circles_insert on public.circles;
create policy circles_insert on public.circles
  for insert to authenticated
  with check (owner_id = auth.uid());

drop policy if exists circles_update on public.circles;
create policy circles_update on public.circles
  for update to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());

drop policy if exists circles_delete on public.circles;
create policy circles_delete on public.circles
  for delete to authenticated
  using (owner_id = auth.uid());

-- circle_members: co-members read; direct insert only for the circle owner
-- adding themselves is handled by create_circle(); everyone else joins via
-- join_circle_by_code(). Members may leave; owners may remove members.
drop policy if exists circle_members_select on public.circle_members;
create policy circle_members_select on public.circle_members
  for select to authenticated
  using (public.is_circle_member(circle_id, auth.uid()));

drop policy if exists circle_members_delete on public.circle_members;
create policy circle_members_delete on public.circle_members
  for delete to authenticated
  using (
    user_id = auth.uid()
    or exists (
      select 1 from public.circles c
      where c.id = circle_id and c.owner_id = auth.uid()
    )
  );
-- (No direct INSERT/UPDATE policy: membership changes go through RPCs.)

-- challenge_enrollments / gem_likes: own rows; like counts via RPC below.
drop policy if exists challenge_enrollments_all_own on public.challenge_enrollments;
create policy challenge_enrollments_all_own on public.challenge_enrollments
  for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists gem_likes_all_own on public.gem_likes;
create policy gem_likes_all_own on public.gem_likes
  for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- gem_comments: authenticated read non-hidden (or own), insert own, delete own.
drop policy if exists gem_comments_select on public.gem_comments;
create policy gem_comments_select on public.gem_comments
  for select to authenticated
  using (is_hidden = false or user_id = auth.uid());

drop policy if exists gem_comments_insert on public.gem_comments;
create policy gem_comments_insert on public.gem_comments
  for insert to authenticated
  with check (user_id = auth.uid() and is_hidden = false);

drop policy if exists gem_comments_delete on public.gem_comments;
create policy gem_comments_delete on public.gem_comments
  for delete to authenticated
  using (user_id = auth.uid());

-- reports: insert own, read own (moderators read via Dashboard/service role).
drop policy if exists reports_insert on public.reports;
create policy reports_insert on public.reports
  for insert to authenticated
  with check (reporter_id = auth.uid());

drop policy if exists reports_select on public.reports;
create policy reports_select on public.reports
  for select to authenticated
  using (reporter_id = auth.uid());

-- ---------------------------------------------------------------------------
-- RPCs
-- ---------------------------------------------------------------------------

-- Create a circle and join it as owner. Returns id + invite code to share.
create or replace function public.create_circle(p_name text)
returns table (circle_id uuid, invite_code text)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_circle public.circles;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if char_length(trim(p_name)) < 1 then
    raise exception 'circle name is required';
  end if;
  insert into public.circles (name, owner_id)
  values (trim(p_name), auth.uid())
  returning * into v_circle;
  insert into public.circle_members (circle_id, user_id, role)
  values (v_circle.id, auth.uid(), 'owner');
  return query select v_circle.id, v_circle.invite_code;
end;
$$;

-- Join a circle by its unguessable invite code. Idempotent.
create or replace function public.join_circle_by_code(p_code text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_circle_id uuid;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  select id into v_circle_id
  from public.circles
  where invite_code = trim(p_code);
  if v_circle_id is null then
    raise exception 'invalid invite code';
  end if;
  insert into public.circle_members (circle_id, user_id, role)
  values (v_circle_id, auth.uid(), 'member')
  on conflict (circle_id, user_id) do nothing;
  return v_circle_id;
end;
$$;

-- Private leaderboard for one circle. Caller must be a member.
-- p_period: 'week' (last 7 days incl. today) or 'all'.
create or replace function public.circle_leaderboard(
  p_circle_id uuid,
  p_period text default 'week'
)
returns table (
  user_id uuid,
  display_name text,
  verses bigint,
  goal_days bigint,
  active_days bigint,
  rank bigint
)
language plpgsql
security definer
set search_path = public
stable
as $$
begin
  if auth.uid() is null or not public.is_circle_member(p_circle_id, auth.uid()) then
    raise exception 'not a member of this circle';
  end if;
  if p_period not in ('week', 'all') then
    raise exception 'period must be week or all';
  end if;
  return query
  with totals as (
    select
      m.user_id,
      coalesce(p.display_name, 'Reader') as display_name,
      coalesce(sum(rd.verses), 0)::bigint as verses,
      coalesce(sum(case when rd.verses >= rd.goal then 1 else 0 end), 0)::bigint as goal_days,
      coalesce(sum(case when rd.verses > 0 then 1 else 0 end), 0)::bigint as active_days
    from public.circle_members m
    left join public.profiles p on p.id = m.user_id
    left join public.reading_days rd
      on rd.user_id = m.user_id
     and (p_period = 'all' or rd.day >= current_date - interval '6 days')
    where m.circle_id = p_circle_id
    group by m.user_id, p.display_name
  )
  select
    t.user_id, t.display_name, t.verses, t.goal_days, t.active_days,
    rank() over (order by t.verses desc, t.goal_days desc) as rank
  from totals t
  order by t.verses desc, t.goal_days desc, t.display_name asc;
end;
$$;

-- Aggregate like count for a gem (individual likers stay private).
create or replace function public.gem_like_count(p_gem_id text)
returns bigint
language sql
security definer
set search_path = public
stable
as $$
  select count(*) from public.gem_likes where gem_id = p_gem_id;
$$;

-- Delete all of my app data (auth account itself is deleted from the
-- Dashboard / Auth admin API; cascades also clean these tables).
create or replace function public.delete_my_data()
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  delete from public.circles where owner_id = auth.uid();
  delete from public.circle_members where user_id = auth.uid();
  delete from public.reading_days where user_id = auth.uid();
  delete from public.challenge_enrollments where user_id = auth.uid();
  delete from public.gem_likes where user_id = auth.uid();
  delete from public.gem_comments where user_id = auth.uid();
  delete from public.reports where reporter_id = auth.uid();
  delete from public.profiles where id = auth.uid();
end;
$$;

revoke all on function public.create_circle(text) from public, anon;
revoke all on function public.join_circle_by_code(text) from public, anon;
revoke all on function public.circle_leaderboard(uuid, text) from public, anon;
revoke all on function public.gem_like_count(text) from public, anon;
revoke all on function public.delete_my_data() from public, anon;
grant execute on function public.create_circle(text) to authenticated;
grant execute on function public.join_circle_by_code(text) to authenticated;
grant execute on function public.circle_leaderboard(uuid, text) to authenticated;
grant execute on function public.gem_like_count(text) to authenticated;
grant execute on function public.delete_my_data() to authenticated;
