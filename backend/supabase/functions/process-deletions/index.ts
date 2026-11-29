// Little Explorers — process-deletions
//
// Erases every family whose parent asked for deletion (Privacy center →
// "Delete account"). Deleting the auth user cascades through
// parent_accounts → child_profiles → progress, attempts and achievements.
//
// Invoke on a schedule (e.g. hourly) with the CRON_SECRET header:
//   curl -X POST "$SUPABASE_URL/functions/v1/process-deletions" \
//     -H "x-cron-secret: $CRON_SECRET"

import { createClient } from "npm:@supabase/supabase-js@2";

const BATCH_SIZE = 25;

interface DeletionRequest {
  id: string;
  parent_id: string;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return json({ error: "method not allowed" }, 405);
  }

  const expected = Deno.env.get("CRON_SECRET");
  if (!expected || req.headers.get("x-cron-secret") !== expected) {
    return json({ error: "unauthorized" }, 401);
  }

  const admin = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false } },
  );

  const { data: pending, error } = await admin
    .from("deletion_requests")
    .select("id, parent_id")
    .eq("status", "pending")
    .order("requested_at")
    .limit(BATCH_SIZE);

  if (error) return json({ error: error.message }, 500);

  let completed = 0;
  let failed = 0;

  for (const request of (pending ?? []) as DeletionRequest[]) {
    await admin.from("deletion_requests")
      .update({ status: "processing" })
      .eq("id", request.id);

    const { error: deleteError } = await admin.auth.admin.deleteUser(request.parent_id);

    // A user that is already gone counts as erased.
    const ok = !deleteError || deleteError.status === 404;
    await admin.from("deletion_requests").update({
      status: ok ? "completed" : "failed",
      processed_at: new Date().toISOString(),
      error: ok ? null : deleteError?.message ?? "unknown error",
    }).eq("id", request.id);

    ok ? completed++ : failed++;
  }

  return json({ processed: completed + failed, completed, failed });
});

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}
