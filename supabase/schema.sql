-- TalebGo database schema
-- Run this in Supabase SQL Editor for the dedicated TalebGo project.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  education_level text not null default 'Primary'
    check (education_level in ('Primary','Preparatory','Secondary','University')),
  grade text not null default 'First Primary',
  education_system text not null default 'General Egyptian Education',
  university text,
  faculty text,
  role text not null default 'student' check (role in ('student','admin')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.lessons (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  subject text not null,
  day smallint not null check (day between 0 and 6),
  lesson_time time not null,
  lesson_end_time time,
  teacher text,
  location text,
  created_at timestamptz not null default now()
);

create table if not exists public.study_tasks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  subject text not null,
  due_date date,
  completed boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.exams (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  subject text not null,
  exam_date date not null,
  exam_time time,
  created_at timestamptz not null default now()
);

create table if not exists public.notes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  subject text not null,
  body text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.revisions (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text,
  education_level text not null
    check (education_level in ('Primary','Preparatory','Secondary','University')),
  grade text not null,
  subject text not null,
  term text,
  material_type text not null default 'PDF'
    check (material_type in ('PDF','Summary','Worksheet','Practice exam','Other')),
  storage_path text not null,
  published boolean not null default false,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists lessons_user_day_idx on public.lessons(user_id, day);
create index if not exists tasks_user_due_idx on public.study_tasks(user_id, due_date);
create index if not exists exams_user_date_idx on public.exams(user_id, exam_date);
create index if not exists revisions_grade_idx on public.revisions(education_level, grade, published);

-- Automatically create a student profile after sign-up.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'full_name', '')
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- Keep updated_at current.
create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists profiles_set_updated_at on public.profiles;
create trigger profiles_set_updated_at before update on public.profiles
for each row execute procedure public.set_updated_at();

drop trigger if exists notes_set_updated_at on public.notes;
create trigger notes_set_updated_at before update on public.notes
for each row execute procedure public.set_updated_at();

-- Enable Row Level Security on every app table.
alter table public.profiles enable row level security;
alter table public.lessons enable row level security;
alter table public.study_tasks enable row level security;
alter table public.exams enable row level security;
alter table public.notes enable row level security;
alter table public.revisions enable row level security;

-- Profiles: each student can read/update their own profile.
drop policy if exists "Students read own profile" on public.profiles;
create policy "Students read own profile" on public.profiles
for select to authenticated using (id = (select auth.uid()));

drop policy if exists "Students update own profile" on public.profiles;
create policy "Students update own profile" on public.profiles
for update to authenticated using (id = (select auth.uid()))
with check (
  id = (select auth.uid())
  and role = 'student'
);

-- Do not add a profiles SELECT policy that queries profiles itself:
-- that creates recursive RLS evaluation. Admin workflows can read the admin's
-- own profile through "Students read own profile"; any future cross-profile
-- admin access should use a carefully scoped SECURITY DEFINER function.
drop policy if exists "Admins read profiles" on public.profiles;

-- Per-account private data.
do $$
declare tbl text;
begin
  foreach tbl in array array['lessons','study_tasks','exams','notes'] loop
    execute format('drop policy if exists %I on public.%I', 'Users manage own '||tbl, tbl);
    execute format(
      'create policy %I on public.%I for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()))',
      'Users manage own '||tbl, tbl
    );
  end loop;
end $$;

-- Published revision files are visible to students in their matching grade.
drop policy if exists "Students read matching published revisions" on public.revisions;
create policy "Students read matching published revisions" on public.revisions
for select to authenticated
using (
  published = true
  and exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid())
      and p.education_level = revisions.education_level
      and p.grade = revisions.grade
  )
);

drop policy if exists "Admins manage revisions" on public.revisions;
create policy "Admins manage revisions" on public.revisions
for all to authenticated
using (
  exists (select 1 from public.profiles p
          where p.id = (select auth.uid()) and p.role = 'admin')
)
with check (
  exists (select 1 from public.profiles p
          where p.id = (select auth.uid()) and p.role = 'admin')
);

-- Revision PDFs live in a private bucket. Students can download only published,
-- grade-matching files through the revisions table and signed URLs.
insert into storage.buckets (id, name, public)
values ('talebgo-revisions', 'talebgo-revisions', false)
on conflict (id) do nothing;

drop policy if exists "Admins upload revision files" on storage.objects;
create policy "Admins upload revision files" on storage.objects
for insert to authenticated
with check (
  bucket_id = 'talebgo-revisions'
  and exists (select 1 from public.profiles p
              where p.id = (select auth.uid()) and p.role = 'admin')
);

drop policy if exists "Admins update revision files" on storage.objects;
create policy "Admins update revision files" on storage.objects
for update to authenticated
using (
  bucket_id = 'talebgo-revisions'
  and exists (select 1 from public.profiles p
              where p.id = (select auth.uid()) and p.role = 'admin')
)
with check (
  bucket_id = 'talebgo-revisions'
  and exists (select 1 from public.profiles p
              where p.id = (select auth.uid()) and p.role = 'admin')
);

drop policy if exists "Admins delete revision files" on storage.objects;
create policy "Admins delete revision files" on storage.objects
for delete to authenticated
using (
  bucket_id = 'talebgo-revisions'
  and exists (select 1 from public.profiles p
              where p.id = (select auth.uid()) and p.role = 'admin')
);

-- Admins can open uploaded files from the admin library too.
drop policy if exists "Admins read revision files" on storage.objects;
create policy "Admins read revision files" on storage.objects
for select to authenticated
using (
  bucket_id = 'talebgo-revisions'
  and exists (select 1 from public.profiles p
              where p.id = (select auth.uid()) and p.role = 'admin')
);

drop policy if exists "Students download matching revision files" on storage.objects;
create policy "Students download matching revision files" on storage.objects
for select to authenticated
using (
  bucket_id = 'talebgo-revisions'
  and exists (
    select 1
    from public.revisions r
    join public.profiles p on p.id = (select auth.uid())
    where r.storage_path = storage.objects.name
      and r.published = true
      and r.education_level = p.education_level
      and r.grade = p.grade
  )
);

-- Promote an administrator manually after creating their account:
-- update public.profiles set role = 'admin' where id = '<AUTH_USER_UUID>';
