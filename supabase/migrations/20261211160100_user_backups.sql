-- OpenQuran Habit — cloud backup restore points.
-- Payload is the same versioned backup JSON the app exports to a local
-- file (schema_version, app_version, exported_at, checksum, payload).
-- Contains the user's notes/progress, so: own-rows-only RLS, size-capped.

create table if not exists public.user_backups (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null references auth.users (id) on delete cascade,
  label          text not null default 'Backup'
                   check (char_length(label) between 1 and 80),
  schema_version int  not null check (schema_version between 1 and 100),
  payload        jsonb not null,
  checksum       text not null check (char_length(checksum) between 8 and 128),
  size_bytes     int  not null check (size_bytes between 1 and 5242880), -- 5 MB cap
  created_at     timestamptz not null default now()
);

create index if not exists user_backups_user_created_idx
  on public.user_backups (user_id, created_at desc);

alter table public.user_backups enable row level security;

drop policy if exists user_backups_all_own on public.user_backups;
create policy user_backups_all_own on public.user_backups
  for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Keep only the newest 10 restore points per user (older ones are pruned
-- automatically on insert, so free-tier storage stays tiny).
create or replace function public.prune_user_backups()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  delete from public.user_backups
  where user_id = new.user_id
    and id not in (
      select id from public.user_backups
      where user_id = new.user_id
      order by created_at desc
      limit 10
    );
  return new;
end;
$$;

drop trigger if exists user_backups_prune on public.user_backups;
create trigger user_backups_prune
  after insert on public.user_backups
  for each row execute function public.prune_user_backups();

-- Extend delete_my_data() to include backups too.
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
  delete from public.user_backups where user_id = auth.uid();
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
