-- 모집글 자동 만료. 스터디 탭 게시판이 8월 글 5개로 멈춰 있었고, 신규 가입자가
-- 그 죽은 글에 "참여하고싶습니다" 댓글을 남기고 떠났다(2026-11-05).
--
-- 기준은 방장이 직접 정한 deadline 이다. NOT NULL 컬럼이라 모든 글에 값이 있고,
-- 임의의 N주보다 정확하다. 별도 폴백이 필요 없다.
--
-- 숨김은 is_hidden 으로 한다. 배포된 앱(1.14)의 목록 쿼리에서 무조건 걸리는
-- 필터가 is_hidden 뿐이기 때문이다 — status='closed' 로 바꿔도 목록에는 그대로
-- 남는다(status/deadline 필터는 '모집중만' 토글이 켜질 때만 붙고 기본값은 꺼짐).
-- 신고 숨김과 같은 컬럼을 쓰지만 구분은 reports 행 유무로 가능하다.

CREATE EXTENSION IF NOT EXISTS pg_cron;

CREATE OR REPLACE FUNCTION expire_recruit_posts()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_count integer;
BEGIN
    UPDATE recruit_posts
       SET is_hidden = true
     WHERE NOT is_hidden
       AND deadline < now();

    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN v_count;
END;
$$;

-- 방장이 '다시 모집'을 누르면 status/deadline 만 UPDATE 되고 is_hidden 은
-- 그대로 남아 글이 계속 안 보인다. 마감일이 미래로 갱신되면 숨김을 자동 해제.
-- 신고 누적으로 숨겨진 글(기준 5건, hide_reported_recruit_post 와 동일)은 풀지 않는다.
CREATE OR REPLACE FUNCTION unhide_reopened_recruit_post()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF OLD.is_hidden
       AND NEW.is_hidden
       AND NEW.status = 'recruiting'
       AND NEW.deadline > now()
       AND (SELECT count(*) FROM reports r
             WHERE r.target_type = 'recruit_post' AND r.target_id = NEW.id) < 5
    THEN
        NEW.is_hidden := false;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_unhide_reopened_recruit_post ON recruit_posts;
CREATE TRIGGER trg_unhide_reopened_recruit_post
    BEFORE UPDATE ON recruit_posts
    FOR EACH ROW
    EXECUTE FUNCTION unhide_reopened_recruit_post();

-- 매일 09:00 KST(00:00 UTC). 만료는 급하지 않고 푸시도 나가지 않는다.
SELECT cron.unschedule('expire-recruit-posts')
 WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'expire-recruit-posts');

SELECT cron.schedule('expire-recruit-posts', '0 0 * * *', 'SELECT expire_recruit_posts()');

NOTIFY pgrst, 'reload schema';
