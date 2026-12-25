import type { SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2";

// Storage remove/list API의 요청당 최대 항목 수
const STORAGE_BATCH_SIZE = 1000;

// Storage 키는 대소문자를 구분한다. Postgres는 소문자 UUID를 반환하지만
// iOS(Swift UUID 문자열 보간)는 대문자로 업로드하므로 두 케이스를 모두 만든다.
export function bothCases(path: (transform: (id: string) => string) => string): string[] {
  return [path((id) => id.toLowerCase()), path((id) => id.toUpperCase())];
}

// 파일 정리 실패가 호출한 작업(탈퇴 등)을 막지 않도록 best-effort — 에러는 로그로 남긴다.
// 존재하지 않는 경로는 Storage API가 에러 없이 무시한다.
export async function removeFiles(admin: SupabaseClient, bucket: string, paths: string[]): Promise<void> {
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

// 폴더 안의 모든 파일을 삭제한다.
export async function removeFolder(admin: SupabaseClient, bucket: string, folder: string): Promise<void> {
  await removeFiles(admin, bucket, await listFiles(admin, bucket, folder));
}
