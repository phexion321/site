create or replace function public.is_course_student(target_course text)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid())
      and role = 'student'
      and course_id = target_course
  )
$$;

revoke all on function public.is_course_student(text) from public, anon;
grant execute on function public.is_course_student(text) to authenticated;

create table if not exists public.study_posts (
  id uuid primary key default gen_random_uuid(),
  course_id text not null check (course_id in (
    'analytical-chemistry', 'industrial-chemistry', 'mathematics-computer-science',
    'applied-physics-computer-science', 'applied-optics-lasers', 'renewable-energy-technology'
  )),
  author_id uuid not null references auth.users(id) on delete cascade,
  post_type text not null check (post_type in ('question', 'study_group')),
  unit_code text not null default '' check (length(unit_code) <= 32),
  title text not null check (length(btrim(title)) between 1 and 120),
  body text not null check (length(btrim(body)) between 1 and 4000),
  meeting_at timestamptz,
  meeting_place text not null default '' check (length(meeting_place) <= 160),
  created_at timestamptz not null default now()
);

create table if not exists public.study_replies (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.study_posts(id) on delete cascade,
  course_id text not null check (course_id in (
    'analytical-chemistry', 'industrial-chemistry', 'mathematics-computer-science',
    'applied-physics-computer-science', 'applied-optics-lasers', 'renewable-energy-technology'
  )),
  author_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (length(btrim(body)) between 1 and 1500),
  created_at timestamptz not null default now()
);

create index if not exists study_posts_course_created_idx
  on public.study_posts (course_id, created_at desc);
create index if not exists study_replies_post_created_idx
  on public.study_replies (post_id, created_at);

alter table public.study_posts enable row level security;
alter table public.study_replies enable row level security;

grant select, insert, update, delete on public.study_posts to authenticated;
grant select, insert, delete on public.study_replies to authenticated;
grant select, insert, update, delete on public.study_posts to service_role;
grant select, insert, delete on public.study_replies to service_role;

create policy "Read course study posts"
  on public.study_posts for select to authenticated
  using (course_id = (select public.current_profile_course()));
create policy "Students create course study posts"
  on public.study_posts for insert to authenticated
  with check (
    course_id = (select public.current_profile_course())
    and author_id = (select auth.uid())
    and (select public.is_course_student(course_id))
  );
create policy "Students update their own study posts"
  on public.study_posts for update to authenticated
  using (
    author_id = (select auth.uid())
    and (select public.is_course_student(course_id))
  )
  with check (
    course_id = (select public.current_profile_course())
    and author_id = (select auth.uid())
    and (select public.is_course_student(course_id))
  );
create policy "Students delete their own study posts"
  on public.study_posts for delete to authenticated
  using (
    author_id = (select auth.uid())
    and (select public.is_course_student(course_id))
  );

create policy "Read course study replies"
  on public.study_replies for select to authenticated
  using (course_id = (select public.current_profile_course()));
create policy "Students reply in their course"
  on public.study_replies for insert to authenticated
  with check (
    course_id = (select public.current_profile_course())
    and author_id = (select auth.uid())
    and (select public.is_course_student(course_id))
    and exists (
      select 1 from public.study_posts
      where id = post_id and course_id = study_replies.course_id
    )
  );
create policy "Students delete their own study replies"
  on public.study_replies for delete to authenticated
  using (
    author_id = (select auth.uid())
    and (select public.is_course_student(course_id))
  );
