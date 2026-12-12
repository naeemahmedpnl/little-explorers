// Little Explorers — process-deletions
//
// Erases every family whose parent asked for deletion (Privacy center →
// "Delete account"). Deleting the auth user cascades through
// parent_accounts → child_profiles → progress, attempts and achievements.
//
// Failed deletions are retried with backoff (see the deletion_retries
// migration); after MAX_ATTEMPTS they count as needs_attention.
//
// Invoke on a schedule (e.g. hourly) with the CRON_SECRET header:
//   curl -X POST "$SUPABASE_URL/functions/v1/process-deletions" \
//     -H "x-cron-secret: $CRON_SECRET"

import { createClient } from "npm:@supabase/supabase-js@2";

const BATCH_SIZE = 25;
const MAX_ATTEMPTS = 5;

interface DeletionRequest {
  id: string;
  parent_id: string;
  attempts: number;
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

  // Locks the batch in one statement: overlapping runs never share a row,
  // and rows left in "processing" by a crashed run are picked up again.
  const { data: claimed, error } = await admin.rpc("claim_deletion_requests", {
    p_limit: BATCH_SIZE,
    p_max_attempts: MAX_ATTEMPTS,
  });
  if (error) return json({ error: error.message }, 500);

  let completed = 0;
  let failed = 0;

  for (const request of (claimed ?? []) as DeletionRequest[]) {
    let message: string | null = null;
    try {
      const { error: deleteError } = await admin.auth.admin.deleteUser(request.parent_id);
      // A user that is already gone counts as erased (e.g. a retried row).
      if (deleteError && deleteError.status !== 404) message = deleteError.message;
    } catch (e) {
      message = e instanceof Error ? e.message : String(e);
    }

    const ok = message === null;
    const { error: finishError } = await admin.rpc("finish_deletion_request", {
      p_id: request.id,
      p_ok: ok,
      p_error: message,
    });
    // If this write is lost the row stays "processing" and is reclaimed later.
    if (finishError) console.error(`finish ${request.id}: ${finishError.message}`);
    ok ? completed++ : failed++;
  }

  // Requests out of retries need a person: surface them in the cron log.
  const { count: needsAttention } = await admin
    .from("deletion_requests")
    .select("id", { count: "exact", head: true })
    .eq("status", "failed")
    .gte("attempts", MAX_ATTEMPTS);

  if ((needsAttention ?? 0) > 0) {
    console.error(`${needsAttention} deletion request(s) failed ${MAX_ATTEMPTS} times`);
  }

  return json({
    processed: completed + failed,
    completed,
    failed,
    needs_attention: needsAttention ?? 0,
  });
});

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}
