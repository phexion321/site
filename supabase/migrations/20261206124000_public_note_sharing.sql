insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'fost-note-submissions',
  'fost-note-submissions',
  false,
  20971520,
  array['application/pdf']
)
on conflict (id) do update
set public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'fost-approved-notes',
  'fost-approved-notes',
  true,
  20971520,
  array['application/pdf']
)
on conflict (id) do update
set public = true,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

create table if not exists public.course_note_submissions (
  id uuid primary key default gen_random_uuid(),
  course_id text not null check (course_id in (
    'analytical-chemistry', 'industrial-chemistry', 'mathematics-computer-science',
    'applied-physics-computer-science', 'applied-optics-lasers', 'renewable-energy-technology'
  )),
  study_year smallint not null check (study_year between 1 and 4),
  semester smallint not null check (semester between 1 and 2),
  unit_code text not null default '' check (char_length(unit_code) <= 32),
  title text not null check (char_length(title) between 1 and 120),
  original_filename text not null check (char_length(original_filename) between 1 and 180),
  file_path text not null unique check (
    file_path ~ '^(analytical-chemistry|industrial-chemistry|mathematics-computer-science|applied-physics-computer-science|applied-optics-lasers|renewable-energy-technology)/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.]pdf$'
  ),
  public_path text unique check (
    public_path is null or public_path ~ '^(analytical-chemistry|industrial-chemistry|mathematics-computer-science|applied-physics-computer-science|applied-optics-lasers|renewable-energy-technology)/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.]pdf$'
  ),
  rights_confirmed boolean not null default false,
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  check (rights_confirmed),
  check ((status = 'approved') = (public_path is not null))
);

create index if not exists course_note_submissions_public_lookup_idx
  on public.course_note_submissions (course_id, study_year, semester, created_at desc)
  where status = 'approved';

alter table public.course_note_submissions enable row level security;
revoke all on public.course_note_submissions from anon, authenticated;
grant select, insert on public.course_note_submissions to anon;
grant select on public.course_note_submissions to authenticated;
grant all on public.course_note_submissions to service_role;

drop policy if exists "Public can read approved course notes" on public.course_note_submissions;
create policy "Public can read approved course notes"
  on public.course_note_submissions for select to anon, authenticated
  using (status = 'approved');

drop policy if exists "Public can submit notes for review" on public.course_note_submissions;
create policy "Public can submit notes for review"
  on public.course_note_submissions for insert to anon
  with check (
    status = 'pending'
    and public_path is null
    and rights_confirmed
  );

drop policy if exists "Public can read course classes" on public.scheduled_classes;
create policy "Public can read course classes"
  on public.scheduled_classes for select to anon using (true);
drop policy if exists "Public can read course lecturers" on public.course_lecturers;
create policy "Public can read course lecturers"
  on public.course_lecturers for select to anon using (true);
drop policy if exists "Public can read course notes" on public.course_notes;
create policy "Public can read course notes"
  on public.course_notes for select to anon using (true);
drop policy if exists "Public can read course venues" on public.unit_venues;
create policy "Public can read course venues"
  on public.unit_venues for select to anon using (true);

grant select on public.scheduled_classes, public.course_lecturers,
  public.course_notes, public.unit_venues to anon;

drop policy if exists "Anonymous upload of pending course note PDFs" on storage.objects;
create policy "Anonymous upload of pending course note PDFs"
  on storage.objects for insert to anon
  with check (
    bucket_id = 'fost-note-submissions'
    and name ~ '^(analytical-chemistry|industrial-chemistry|mathematics-computer-science|applied-physics-computer-science|applied-optics-lasers|renewable-energy-technology)/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.]pdf$'
  );
