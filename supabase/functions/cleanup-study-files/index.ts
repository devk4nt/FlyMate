import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { bothCases, removeFolder } from "../_shared/storage.ts";

// studies DELETE Database Webhook이 호출한다. 설정: supabase_study_cleanup_setup.md
//
// 스터디 row는 앱 삭제, 방장 단독 탈퇴 트리거, 회원 탈퇴 RPC 등 여러 경로로 삭제되고
// videos row는 CASCADE로 사라지므로, 경로별로 처리하지 않고 여기서 폴더째 정리한다.

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function respond(status: number, body: Record<string, string>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

serve(async (req) => {
  try {
    const webhookSecret = Deno.env.get("STUDY_CLEANUP_WEBHOOK_SECRET")?.trim();
    if (!webhookSecret) {
      throw new Error("STUDY_CLEANUP_WEBHOOK_SECRET is not configured");
    }
    if (req.headers.get("x-webhook-secret") !== webhookSecret) {
      return respond(401, { error: "Unauthorized" });
    }

    const payload = await req.json();
    if (payload.type !== "DELETE" || payload.schema !== "public" || payload.table !== "studies") {
      return respond(200, { message: "Ignored" });
    }
    const studyID = payload.old_record?.id;
    if (typeof studyID !== "string" || !UUID_PATTERN.test(studyID)) {
      return respond(400, { error: "Invalid webhook record" });
    }

    const supabaseAdmin = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
      { auth: { autoRefreshToken: false, persistSession: false } }
    );

    // 파일 삭제는 되돌릴 수 없으므로 스터디가 실제로 없어졌는지 확인한 뒤에만 진행한다
    const { data: study, error } = await supabaseAdmin
      .from("studies")
      .select("id")
      .eq("id", studyID)
      .maybeSingle();
    if (error) throw new Error(`Study lookup failed: ${error.message}`);
    if (study) return respond(409, { error: "Study still exists" });

    for (const bucket of ["videos", "thumbnails"]) {
      for (const folder of bothCases((c) => c(studyID))) {
        await removeFolder(supabaseAdmin, bucket, folder);
      }
    }
    return respond(200, { message: "Study files cleaned up" });
  } catch (err) {
    console.error("cleanup-study-files error:", (err as Error).message);
    return respond(500, { error: "Internal server error" });
  }
});
