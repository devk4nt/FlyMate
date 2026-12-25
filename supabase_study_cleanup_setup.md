# 스터디 삭제 시 Storage 파일 정리 설정

`studies` row가 삭제되면 `cleanup-study-files` Edge Function이 `videos`, `thumbnails` 버킷의
`{studyID}/` 폴더를 정리합니다. 앱에서의 삭제, 방장 단독 탈퇴, 회원 탈퇴 등 삭제 경로와 무관하게
동작하며 앱 업데이트가 필요 없습니다.

**staging에서 아래 1~4를 마치고 검증한 뒤 prod에 적용합니다.**

## 1. 시크릿 등록

프로젝트마다 충분히 긴 임의 문자열을 사용합니다.

```bash
supabase secrets set STUDY_CLEANUP_WEBHOOK_SECRET=replace-with-a-long-random-secret --project-ref <ref>
```

## 2. Edge Function 배포

함수 자체가 `x-webhook-secret`을 검사하므로 JWT 검증 없이 배포합니다.

```bash
supabase functions deploy cleanup-study-files --no-verify-jwt --project-ref <ref>
```

## 3. Database Webhook 생성

Supabase Dashboard의 **Database > Webhooks**에서 만듭니다.

- 이름: `cleanup-files-on-study-delete`
- 테이블: `public.studies`
- 이벤트: `DELETE`
- 방식: Supabase Edge Function
- 함수: `cleanup-study-files`
- HTTP 헤더: `x-webhook-secret: <STUDY_CLEANUP_WEBHOOK_SECRET과 같은 값>`

## 4. 확인

1. 테스트 계정으로 스터디를 만들고 영상을 올립니다.
2. 혼자 남은 방장으로 스터디를 탈퇴합니다.
3. 두 버킷에 `{studyID}/` 폴더가 없고 Edge Function Logs의 응답이 `200`인지 확인합니다.

웹훅은 실패해도 재시도되지 않습니다. 파일 조회·삭제에 실패하면 응답은 `200`이어도 로그에
`Storage list failed` / `Storage remove failed`가 남으므로 로그도 함께 확인합니다.
