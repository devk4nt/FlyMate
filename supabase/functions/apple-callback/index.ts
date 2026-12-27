import { serve } from "https://deno.land/std@0.177.0/http/server.ts";

// Android용 Sign in with Apple(웹) 콜백.
// Apple이 결과를 form POST로 보내면, 그대로 앱의 콜백 액티비티(signinwithapple://)로 넘긴다.
// 토큰 검증은 앱이 전달받은 id_token을 Supabase Auth에 보낼 때 nonce와 함께 이뤄진다.
//
// 배포: supabase functions deploy apple-callback --no-verify-jwt --project-ref <ref>
// Apple Services ID의 Return URL: https://<ref>.supabase.co/functions/v1/apple-callback

const ANDROID_PACKAGE = "com.flymate.app";
const FORWARDED_KEYS = ["code", "id_token", "state", "user", "error"];

serve(async (req) => {
  if (req.method !== "POST") {
    return new Response("Method Not Allowed", { status: 405 });
  }

  const form = await req.formData();
  const params = new URLSearchParams();
  for (const key of FORWARDED_KEYS) {
    const value = form.get(key);
    if (typeof value === "string") params.set(key, value);
  }

  return new Response(null, {
    status: 307, // sign_in_with_apple 예제 서버와 같은 방식
    headers: {
      Location:
        `intent://callback?${params}#Intent;package=${ANDROID_PACKAGE};scheme=signinwithapple;end`,
      "Cache-Control": "no-store",
    },
  });
});
