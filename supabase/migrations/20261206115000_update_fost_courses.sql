do $$
declare
  table_name text;
  constraint_name text;
  legacy_and_current_courses text[] := array[
    'analytical-chemistry',
    'industrial-chemistry',
    'mathematics-computer-science',
    'applied-physics-computer-science',
    'applied-optics-lasers',
    'renewable-energy-technology',
    'computer-science',
    'mathematics',
    'physics',
    'chemistry',
    'biology-biotechnology',
    'statistics',
    'actuarial-science'
  ];
begin
  foreach table_name in array array[
    'profiles',
    'scheduled_classes',
    'course_lecturers',
    'course_notes',
    'unit_venues',
    'study_posts',
    'study_replies'
  ]
  loop
    if to_regclass(format('public.%I', table_name)) is not null then
      constraint_name := table_name || '_course_id_check';
      execute format('alter table public.%I drop constraint if exists %I', table_name, constraint_name);
      execute format(
        'alter table public.%I add constraint %I check (course_id = any (%L::text[]))',
        table_name,
        constraint_name,
        legacy_and_current_courses
      );
    end if;
  end loop;
end
$$;
