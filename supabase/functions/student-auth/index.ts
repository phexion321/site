import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS"
};
const courses = new Set([
  "analytical-chemistry", "industrial-chemistry", "mathematics-computer-science",
  "applied-physics-computer-science", "applied-optics-lasers", "renewable-energy-technology"
]);

const supabaseUrl = Deno.env.get("SUPABASE_URL");
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
const anonKey = Deno.env.get("SUPABASE_ANON_KEY");

if (!supabaseUrl || !serviceRoleKey || !anonKey) {
  throw new Error("Supabase URL, service-role key and anon key are required.");
}

const admin = createClient(supabaseUrl, serviceRoleKey, {
  auth: { autoRefreshToken: false, persistSession: false }
});

function response(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" }
  });
}

function normalizeAdmissionNumber(value: unknown) {
  if (typeof value !== "string") return null;
  const admissionNumber = value.trim().toUpperCase();
  return /^[A-Z0-9][A-Z0-9/._-]{2,39}$/.test(admissionNumber) ? admissionNumber : null;
}

async function internalEmail(admissionNumber: string) {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(admissionNumber));
  const hash = Array.from(new Uint8Array(digest), byte => byte.toString(16).padStart(2, "0")).join("");
  return `student-${hash}@portal.example.com`;
}

async function signIn(email: string, password: string) {
  const client = createClient(supabaseUrl!, anonKey!, {
    auth: { autoRefreshToken: false, persistSession: false }
  });
  return client.auth.signInWithPassword({ email, password });
}

async function createStudentAccount(
  admissionNumber: string,
  password: string,
  courseId: string,
  studyYear: number,
  semester: number
) {
  const email = await internalEmail(admissionNumber);
  const { data: created, error: createError } = await admin.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
    user_metadata: { admission_number: admissionNumber }
  });
  if (createError || !created.user) {
    return { error: createError?.message || "Could not create the student account.", status: 409 };
  }

  const { error: profileError } = await admin.from("profiles").insert({
    id: created.user.id,
    admission_number: admissionNumber,
    role: "student",
    course_id: courseId,
    study_year: studyYear,
    semester
  });
  if (profileError) {
    const { error: cleanupError } = await admin.auth.admin.deleteUser(created.user.id);
    if (cleanupError) console.error("Could not remove the incomplete student account:", cleanupError);
    throw profileError;
  }

  return { registered: true };
}

Deno.serve(async request => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (request.method !== "POST") return response({ error: "Method not allowed." }, 405);

  let body: Record<string, unknown>;
  try {
    body = await request.json();
  } catch {
    return response({ error: "Request body must be valid JSON." }, 400);
  }

  const admissionNumber = normalizeAdmissionNumber(body.admissionNumber);
  const password = typeof body.password === "string" ? body.password : "";
  if (!admissionNumber) return response({ error: "Enter a valid admission number." }, 400);
  if (password.length < 8 || password.length > 128) {
    return response({ error: "Password must be between 8 and 128 characters." }, 400);
  }

  try {
    if (body.action === "register") {
      const courseId = typeof body.courseId === "string" ? body.courseId : "";
      const yearMatch = typeof body.year === "string" ? /^Year ([1-4])$/.exec(body.year) : null;
      const semesterMatch = typeof body.semester === "string" ? /^Semester ([1-2])$/.exec(body.semester) : null;
      if (!courses.has(courseId)) return response({ error: "Select a valid course." }, 400);
      if (!yearMatch || !semesterMatch) return response({ error: "Select a valid year and semester." }, 400);

      const result = await createStudentAccount(
        admissionNumber,
        password,
        courseId,
        Number(yearMatch[1]),
        Number(semesterMatch[1])
      );
      if ("error" in result) return response({ error: result.error }, result.status);
      return response(result);
    }

    if (body.action === "login") {
      const { data: profile, error: profileError } = await admin
        .from("profiles")
        .select("id, admission_number, role, course_id, study_year, semester")
        .eq("admission_number", admissionNumber)
        .eq("role", "student")
        .maybeSingle();
      if (profileError) throw profileError;
      if (!profile) return response({ error: "Admission number or password is incorrect." }, 401);

      const { data: authenticated, error: loginError } = await signIn(await internalEmail(admissionNumber), password);
      if (loginError || !authenticated.session) {
        return response({ error: "Admission number or password is incorrect." }, 401);
      }
      return response({ session: authenticated.session, profile });
    }

    return response({ error: "Unsupported authentication action." }, 400);
  } catch (error) {
    console.error("Student authentication failed:", error);
    return response({ error: "Student authentication failed. Check Edge Function logs." }, 500);
  }
});
