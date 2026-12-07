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

create or replace function public.current_profile_course()
returns text
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select course_id
  from public.profiles
  where id = (select auth.uid())
$$;

create or replace function public.is_course_rep(target_course text)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.profiles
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
alter table public.scheduled_classes enable row level security;
alter table public.unit_venues enable row level security;

revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
grant select, insert, update, delete on public.scheduled_classes, public.unit_venues to authenticated;
grant select on public.scheduled_classes, public.unit_venues to anon;

drop policy if exists "Rep reads own profile" on public.profiles;
create policy "Rep reads own profile"
  on public.profiles for select to authenticated
  using (id = (select auth.uid()));

drop policy if exists "Authenticated users read own course classes" on public.scheduled_classes;
create policy "Authenticated users read own course classes"
  on public.scheduled_classes for select to authenticated
  using (course_id = (select public.current_profile_course()));

drop policy if exists "Assigned reps add course classes" on public.scheduled_classes;
create policy "Assigned reps add course classes"
  on public.scheduled_classes for insert to authenticated
  with check ((select public.is_course_rep(course_id)));

drop policy if exists "Assigned reps update course classes" on public.scheduled_classes;
create policy "Assigned reps update course classes"
  on public.scheduled_classes for update to authenticated
  using ((select public.is_course_rep(course_id)))
  with check ((select public.is_course_rep(course_id)));

drop policy if exists "Assigned reps delete course classes" on public.scheduled_classes;
create policy "Assigned reps delete course classes"
  on public.scheduled_classes for delete to authenticated
  using ((select public.is_course_rep(course_id)));

drop policy if exists "Authenticated users read own course venues" on public.unit_venues;
create policy "Authenticated users read own course venues"
  on public.unit_venues for select to authenticated
  using (course_id = (select public.current_profile_course()));

drop policy if exists "Assigned reps add course venues" on public.unit_venues;
create policy "Assigned reps add course venues"
  on public.unit_venues for insert to authenticated
  with check ((select public.is_course_rep(course_id)));

drop policy if exists "Assigned reps update course venues" on public.unit_venues;
create policy "Assigned reps update course venues"
  on public.unit_venues for update to authenticated
  using ((select public.is_course_rep(course_id)))
  with check ((select public.is_course_rep(course_id)));

drop policy if exists "Assigned reps delete course venues" on public.unit_venues;
create policy "Assigned reps delete course venues"
  on public.unit_venues for delete to authenticated
  using ((select public.is_course_rep(course_id)));
