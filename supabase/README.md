# MMU FOST Faculty Portal

The portal is public and does not require an account or sign-in. Visitors choose a degree course, year and semester to view its portal pages.

After choosing a course, use the Home page links for announcements, search, the faculty calendar, deadlines, resources and course-representative contacts. The top navigation is reserved for the core course sections.

## Class representative access

Students can continue to browse without signing in. Course representatives use the **Class rep sign in** button to access their assigned course's schedule and venue entry forms.

To provision a representative:

1. Apply `migrations/20261206144500_class_rep_schedule_venues.sql` in the Supabase SQL Editor.
2. In Supabase **Authentication → Users**, create an account for the representative with their individual email and a temporary password. Give the password to that representative securely; do not use a shared rep password.
3. Copy that Auth user's UUID. In the SQL Editor, assign the account to exactly one course (replace the UUID and course ID):

   ```sql
   insert into public.profiles (id, role, course_id)
   values ('AUTH-USER-UUID', 'rep', 'mathematics-computer-science');
   ```

4. Give the representative the sign-in email and temporary password and ask them to change their password after signing in.

Supported course IDs are listed in the public-content section below. Database row-level security checks the representative's assigned course for every insert, so changing browser data cannot grant access to another course. Do not assign a student account the `rep` role.

## Run locally

Serve the workspace over HTTP so the public content file can load:

```sh
python3 -m http.server 4173
```

Then open `http://localhost:4173`.

## Update public faculty content

Announcements, faculty events, deadlines, resources and course representative contacts are loaded from `portal-content.json`. Edit that file and redeploy the site to publish updates. These public content lists are read-only in the browser; PDF submissions use the moderation process below. All listed content is public, so only add contact numbers and links approved for public sharing.

Each entry's `courseId` is optional; omit it for faculty-wide content. Use one of these IDs for course-specific entries:

- `analytical-chemistry`
- `industrial-chemistry`
- `mathematics-computer-science`
- `applied-physics-computer-science`
- `applied-optics-lasers`
- `renewable-energy-technology`

Content formats:

```json
{
  "announcements": [
    { "title": "Notice title", "body": "Notice details", "date": "2026-12-06", "courseId": "analytical-chemistry", "url": "https://example.org", "linkLabel": "Read more" }
  ],
  "events": [
    { "title": "Faculty event", "description": "Event details", "date": "2026-12-10", "startTime": "10:00", "endTime": "12:00", "location": "Venue" }
  ],
  "deadlines": [
    { "title": "Assignment 1", "description": "Submit online", "dueDate": "2026-12-15", "courseId": "industrial-chemistry" }
  ],
  "resources": [
    { "title": "Unit notes", "description": "Lecture notes", "category": "Notes", "url": "https://example.org/notes", "courseId": "mathematics-computer-science", "unitCode": "ABC 101", "year": "Year 1", "semester": "Semester 1" }
  ],
  "courseRepresentatives": [
    { "courseId": "analytical-chemistry", "representative": { "name": "Name", "phone": "+254..." }, "assistants": [{ "name": "Name", "phone": "+254..." }] }
  ]
}
```

For a PDF hosted with the portal, place the file under `assets/resources/` and use its project-relative path in the resource `url`. The locally hosted OpenStax and MIT OpenCourseWare PDFs added here are licensed CC BY-NC-SA 4.0; preserve their attribution and license notices, use them non-commercially, and share adaptations under the same license. Larger OpenStax textbooks remain linked from their official host. MMU programme-page entries are references only and are explicitly not presented as curriculum PDFs.

Keep the top-level lists in the file, even when they are empty. Course representative contacts are listed for all six degree courses; use `null` for an unfilled representative and an empty array when assistant details are not yet available.

## Public PDF submissions

Visitors can submit PDFs without signing in from the **PDFs & notes** page. Submissions are private and do not appear in the portal until a moderator reviews them. Files are limited to PDF format and 20 MB; submitters must confirm they have permission to share the material and that it contains no private information. Anonymous uploads do not currently have CAPTCHA or a server-side rate limit; consider adding abuse controls before sharing the portal widely.

To enable submissions:

1. Create a Supabase project at [supabase.com](https://supabase.com/). Keep the database password private.
2. In the project's **SQL Editor**, run the migration files in this order for a fresh project:
   - `migrations/20261204150000_class_portal.sql`
   - `migrations/20261206115000_update_fost_courses.sql`
   - `migrations/20261206124000_public_note_sharing.sql`
   
   For an existing portal database with the course tables already created, apply only the final note-sharing migration if it has not already been applied. The older signup and study-community migrations are not required by the current portal.
3. In the Supabase dashboard's **Project Settings → API Keys**, copy the **Project URL** and a **publishable** key (or legacy public `anon` key). Do not use a secret or service-role key.
4. Replace `SUPABASE_URL` and `SUPABASE_ANON_KEY` in `index.html` with those public values, then redeploy/reload the site. The form stays disabled while either value is still a placeholder.
5. Keep the Supabase project active so the portal can load and accept submissions.

To review and publish a submission in the Supabase dashboard:

1. Open `course_note_submissions` and find a row with `status = 'pending'`.
2. Review the matching PDF in the private `fost-note-submissions` bucket. Check its contents, attribution and sharing permission.
3. For an approved PDF, download it from the private bucket and upload it to the public `fost-approved-notes` bucket using the same `file_path`.
4. Update that row's `status` to `approved`, `public_path` to the copied path, and `reviewed_at` to the current time. Only approved rows and files are visible to visitors.
5. For a rejected file, set `status` to `rejected` and optionally delete the private file.

The database only allows visitors to insert pending submissions and read approved records. Visitors cannot approve, edit or delete submissions. The portal no longer exposes the sign-in-dependent Study Community or Rep Dashboard.

## Legacy Supabase files

The earlier authentication migrations and `student-auth` Edge Function are retained for existing project history, but are no longer linked from the public portal. Public course data and approved shared PDFs use the anonymous read policies in the latest migration; note submissions do not require a portal account.
