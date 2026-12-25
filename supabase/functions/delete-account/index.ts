import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient, type SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2";
import { create } from "https://deno.land/x/djwt@v3.0.2/mod.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

// Sign in with Apple 토큰 revoke (App Store 심사 요구사항 — 계정 삭제 시 필수)
// 필요한 secrets: APPLE_TEAM_ID, APPLE_KEY_ID, APPLE_PRIVATE_KEY(.p8 내용), APPLE_CLIENT_ID(번들 ID)
async function revokeAppleTokens(authorizationCode: string): Promise<void> {
  const teamID = Deno.env.get("APPLE_TEAM_ID");
  const keyID = Deno.env.get("APPLE_KEY_ID");
  const privateKeyPem = Deno.env.get("APPLE_PRIVATE_KEY");
  const clientID = Deno.env.get("APPLE_CLIENT_ID");
  if (!teamID || !keyID || !privateKeyPem || !clientID) {
    throw new Error("Apple revoke secrets not configured");
  }

  const base64 = privateKeyPem
    .replace(/-----BEGIN PRIVATE KEY-----|-----END PRIVATE KEY-----|\s/g, "");
  const der = Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8",
    der,
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["sign"]
  );

  const now = Math.floor(Date.now() / 1000);
  const clientSecret = await create(
    { alg: "ES256", kid: keyID },
    { iss: teamID, iat: now, exp: now + 300, aud: "https://appleid.apple.com", sub: clientID },
    key
  );

  // authorization code → refresh token 교환
  const tokenRes = await fetch("https://appleid.apple.com/auth/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      client_id: clientID,
      client_secret: clientSecret,
      code: authorizationCode,
      grant_type: "authorization_code",
    }),
  });
  if (!tokenRes.ok) {
    throw new Error(`Apple token exchange failed: ${tokenRes.status} ${await tokenRes.text()}`);
  }
  const { refresh_token } = await tokenRes.json();

  const revokeRes = await fetch("https://appleid.apple.com/auth/revoke", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      client_id: clientID,
      client_secret: clientSecret,
      token: refresh_token,
      token_type_hint: "refresh_token",
    }),
  });
  if (!revokeRes.ok) {
    throw new Error(`Apple token revoke failed: ${revokeRes.status}`);
  }
}

// Storage remove/list API의 요청당 최대 항목 수
const STORAGE_BATCH_SIZE = 1000;

// Storage 키는 대소문자를 구분한다. Postgres는 소문자 UUID를 반환하지만
// iOS(Swift UUID 문자열 보간)는 대문자로 업로드하므로 두 케이스를 모두 만든다.
function bothCases(path: (transform: (id: string) => string) => string): string[] {
  return [path((id) => id.toLowerCase()), path((id) => id.toUpperCase())];
}

// 파일 정리 실패가 탈퇴 자체를 막지 않도록 best-effort — 에러는 로그로 남긴다.
// 존재하지 않는 경로는 Storage API가 에러 없이 무시한다.
async function removeFiles(admin: SupabaseClient, bucket: string, paths: string[]): Promise<void> {
  for (let i = 0; i < paths.length; i += STORAGE_BATCH_SIZE) {
    const batch = paths.slice(i, i + STORAGE_BATCH_SIZE);
    const { error } = await admin.storage.from(bucket).remove(batch);
    if (error) {
      console.error(`Storage remove failed (${bucket}, ${batch.length} paths):`, error.message);
    }
  }
}

// 폴더 안의 모든 파일 경로를 조회한다 (조회 실패 시 그때까지 찾은 경로만 반환).
async function listFiles(admin: SupabaseClient, bucket: string, folder: string): Promise<string[]> {
  const paths: string[] = [];
  while (true) {
    const { data, error } = await admin.storage
      .from(bucket)
      .list(folder, { limit: STORAGE_BATCH_SIZE, offset: paths.length });
    if (error) {
      console.error(`Storage list failed (${bucket}):`, error.message);
      return paths;
    }
    if (data.length === 0) return paths;
    paths.push(...data.map((file) => `${folder}/${file.name}`));
  }
}

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    // 요청자의 JWT에서 사용자 ID 추출
    const supabaseClient = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
      {
        global: {
          headers: { Authorization: req.headers.get("Authorization")! },
        },
      }
    );

    const { data: { user }, error: userError } = await supabaseClient.auth.getUser();
    if (userError || !user) {
      return new Response(
        JSON.stringify({ error: "Unauthorized" }),
        { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Apple 계정: 클라이언트가 재인증으로 받아온 authorization code로 토큰 revoke
    let appleAuthorizationCode: string | null = null;
    try {
      const body = await req.json();
      appleAuthorizationCode = body?.apple_authorization_code ?? null;
    } catch {
      // body 없음 (카카오 계정 등) — 무시
    }
    if (appleAuthorizationCode) {
      try {
        await revokeAppleTokens(appleAuthorizationCode);
      } catch (e) {
        // ponytail: revoke 실패(코드 만료 등)가 탈퇴 자체를 막지 않도록 best-effort
        console.error("Apple token revoke failed:", (e as Error).message);
      }
    }

    // Admin 클라이언트로 사용자 삭제 (CASCADE로 관련 데이터 자동 삭제)
    const supabaseAdmin = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
      { auth: { autoRefreshToken: false, persistSession: false } }
    );

    // 모든 스터디의 영상·피드백·댓글 삭제 + 남은 글의 멘션 '@탈퇴한사용자' 치환
    // 삭제된 영상의 (study_id, video_id)를 반환받아 Storage 파일 정리에 사용
    const { data: deletedVideos, error: removeError } = await supabaseAdmin.rpc(
      "remove_user_content_all_studies",
      { p_user_id: user.id }
    );
    if (removeError) {
      return new Response(
        JSON.stringify({ error: removeError.message }),
        { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Storage 파일 정리 (영상, 썸네일, 프로필 이미지, 빠른 피드백)
    const videoRows = (deletedVideos ?? []) as { study_id: string; video_id: string }[];
    await removeFiles(
      supabaseAdmin,
      "videos",
      videoRows.flatMap((r) => bothCases((c) => `${c(r.study_id)}/${c(r.video_id)}.mp4`))
    );
    await removeFiles(
      supabaseAdmin,
      "thumbnails",
      videoRows.flatMap((r) => bothCases((c) => `${c(r.study_id)}/${c(r.video_id)}.jpg`))
    );
    await removeFiles(supabaseAdmin, "profile-images", bothCases((c) => `${c(user.id)}.jpg`));

    // 빠른 피드백 파일: quick/{userID}/{requestID}.mp4|.jpg
    // DB row는 CASCADE로 삭제되지만 파일은 남는다. 요청 생성에 실패해 row가 없는
    // 업로드까지 정리되도록 DB가 아닌 폴더 목록을 기준으로 삭제한다.
    for (const bucket of ["videos", "thumbnails"]) {
      for (const folder of bothCases((c) => `quick/${c(user.id)}`)) {
        await removeFiles(supabaseAdmin, bucket, await listFiles(supabaseAdmin, bucket, folder));
      }
    }

    // Auth 사용자 삭제 (users, study_members, notifications는 CASCADE 삭제)
    const { error: deleteError } = await supabaseAdmin.auth.admin.deleteUser(user.id);
    if (deleteError) {
      return new Response(
        JSON.stringify({ error: deleteError.message }),
        { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    return new Response(
      JSON.stringify({ message: "Account deleted successfully" }),
      { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (err) {
    return new Response(
      JSON.stringify({ error: (err as Error).message }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }
});
