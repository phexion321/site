create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  student_id text unique,
  role text not null check (role in ('student', 'rep')),
  course_id text not null check (course_id in (
    'analytical-chemistry', 'industrial-chemistry', 'mathematics-computer-science',
    'applied-physics-computer-science', 'applied-optics-lasers', 'renewable-energy-technology'
  )),
  study_year smallint check (study_year between 1 and 4),
  semester smallint check (semester between 1 and 2),
  created_at timestamptz not null default now(),
  check (
    (role = 'student' and student_id is not null and study_year is not null and semester is not null)
    or (role = 'rep' and student_id is null)
  )
);

create table if not exists public.student_roster (
  student_id text primary key,
  course_id text not null check (course_id in (
    'analytical-chemistry', 'industrial-chemistry', 'mathematics-computer-science',
    'applied-physics-computer-science', 'applied-optics-lasers', 'renewable-energy-technology'
  )),
  study_year smallint not null check (study_year between 1 and 4),
  semester smallint not null check (semester between 1 and 2),
  claimed_by uuid unique references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.scheduled_classes (
  id uuid primary key default gen_random_uuid(),
  course_id text not null check (course_id in (
    'analytical-chemistry', 'industrial-chemistry', 'mathematics-computer-science',
    'applied-physics-computer-science', 'applied-optics-lasers', 'renewable-energy-technology'
  )),
  study_year smallint not null check (study_year between 1 and 4),
  semester smallint not null check (semester between 1 and 2),
  day text not null check (day in ('Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday')),
  starts_at time not null,
  ends_at time not null,
  unit_code text not null,
  unit_name text not null,
  lecturer text not null,
  venue text not null,
  created_at timestamptz not null default now(),
  check (ends_at > starts_at)
);

create table if not exists public.course_lecturers (
  id uuid primary key default gen_random_uuid(),
  course_id text not null check (course_id in (
    'analytical-chemistry', 'industrial-chemistry', 'mathematics-computer-science',
    'applied-physics-computer-science', 'applied-optics-lasers', 'renewable-energy-technology'
  )),
  name text not null,
  department text not null,
  units_taught text not null,
  phone text not null default '',
  email text not null default '',
  created_at timestamptz not null default now()
);

create table if not exists public.course_notes (
  id uuid primary key default gen_random_uuid(),
  course_id text not null check (course_id in (
    'analytical-chemistry', 'industrial-chemistry', 'mathematics-computer-science',
    'applied-physics-computer-science', 'applied-optics-lasers', 'renewable-energy-technology'
  )),
  study_year smallint not null check (study_year between 1 and 4),
  semester smallint not null check (semester between 1 and 2),
  unit_code text not null,
  title text not null,
  posted_on date not null default current_date,
  drive_url text not null check (drive_url ~ '^https://(drive|docs)[.]google[.]com/'),
  created_at timestamptz not null default now()
);

create table if not exists public.unit_venues (
  id uuid primary key default gen_random_uuid(),
  course_id text not null check (course_id in (
    'analytical-chemistry', 'industrial-chemistry', 'mathematics-computer-science',
    'applied-physics-computer-science', 'applied-optics-lasers', 'renewable-energy-technology'
  )),
  study_year smallint not null check (study_year between 1 and 4),
  semester smallint not null check (semester between 1 and 2),
  unit_code text not null,
  venue text not null,
  note text not null default '',
  created_at timestamptz not null default now()
);

create index if not exists scheduled_classes_course_period_idx
  on public.scheduled_classes (course_id, study_year, semester);
create index if not exists course_notes_course_period_idx
  on public.course_notes (course_id, study_year, semester);
create index if not exists unit_venues_course_period_idx
  on public.unit_venues (course_id, study_year, semester);
create index if not exists course_lecturers_course_idx
  on public.course_lecturers (course_id);

create or replace function public.current_profile_course()
returns text
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select course_id from public.profiles where id = (select auth.uid())
$$;

create or replace function public.is_course_rep(target_course text)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid())
      and role = 'rep'
      and course_id = target_course
  )
$$;

revoke all on function public.current_profile_course() from public, anon;
revoke all on function public.is_course_rep(text) from public, anon;
grant execute on function public.current_profile_course() to authenticated;
grant execute on function public.is_course_rep(text) to authenticated;

alter table public.profiles enable row level security;
alter table public.student_roster enable row level security;
alter table public.scheduled_classes enable row level security;
alter table public.course_lecturers enable row level security;
alter table public.course_notes enable row level security;
alter table public.unit_venues enable row level security;

revoke all on public.profiles, public.student_roster from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (study_year, semester) on public.profiles to authenticated;
grant select, insert, update, delete on
  public.scheduled_classes, public.course_lecturers, public.course_notes, public.unit_venues
  to authenticated;
grant select, insert, update, delete on
  public.profiles, public.student_roster, public.scheduled_classes,
  public.course_lecturers, public.course_notes, public.unit_venues
  to service_role;

create policy "Users read their own profile"
  on public.profiles for select to authenticated
  using (id = (select auth.uid()));
create policy "Students update their own study period"
  on public.profiles for update to authenticated
  using (id = (select auth.uid()) and role = 'student')
  with check (id = (select auth.uid()) and role = 'student');

create policy "Read own course classes"
  on public.scheduled_classes for select to authenticated
  using (course_id = (select public.current_profile_course()));
create policy "Course reps add classes"
  on public.scheduled_classes for insert to authenticated
  with check ((select public.is_course_rep(course_id)));
create policy "Course reps update classes"
  on public.scheduled_classes for update to authenticated
  using ((select public.is_course_rep(course_id)))
  with check ((select public.is_course_rep(course_id)));
create policy "Course reps delete classes"
  on public.scheduled_classes for delete to authenticated
  using ((select public.is_course_rep(course_id)));

create policy "Read own course lecturers"
  on public.course_lecturers for select to authenticated
  using (course_id = (select public.current_profile_course()));
create policy "Course reps add lecturers"
  on public.course_lecturers for insert to authenticated
  with check ((select public.is_course_rep(course_id)));
create policy "Course reps update lecturers"
  on public.course_lecturers for update to authenticated
  using ((select public.is_course_rep(course_id)))
  with check ((select public.is_course_rep(course_id)));
create policy "Course reps delete lecturers"
  on public.course_lecturers for delete to authenticated
  using ((select public.is_course_rep(course_id)));

create policy "Read own course notes"
  on public.course_notes for select to authenticated
  using (course_id = (select public.current_profile_course()));
create policy "Course reps add notes"
  on public.course_notes for insert to authenticated
  with check ((select public.is_course_rep(course_id)));
create policy "Course reps update notes"
  on public.course_notes for update to authenticated
  using ((select public.is_course_rep(course_id)))
  with check ((select public.is_course_rep(course_id)));
create policy "Course reps delete notes"
  on public.course_notes for delete to authenticated
  using ((select public.is_course_rep(course_id)));

create policy "Read own course venues"
  on public.unit_venues for select to authenticated
  using (course_id = (select public.current_profile_course()));
create policy "Course reps add venues"
  on public.unit_venues for insert to authenticated
  with check ((select public.is_course_rep(course_id)));
create policy "Course reps update venues"
  on public.unit_venues for update to authenticated
  using ((select public.is_course_rep(course_id)))
  with check ((select public.is_course_rep(course_id)));
create policy "Course reps delete venues"
  on public.unit_venues for delete to authenticated
  using ((select public.is_course_rep(course_id)));

-- Create a rep user in Supabase Auth, then assign its auth.users UUID:
-- insert into public.profiles (id, role, course_id)
-- values ('AUTH-USER-UUID', 'rep', 'mathematics-computer-science');
