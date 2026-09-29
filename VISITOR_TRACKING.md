# 방문 기록

- `visitor-tracking.js`를 메인, 로그인, 회원가입, 예약, 내 예약 페이지에서 실행합니다. 통계 UI는 없습니다.
- 브라우저 localStorage에 무작위 UUID를 저장합니다. 계정 ID, 이름, 연락처, IP, 페이지 URL은 방문 테이블에 저장하지 않습니다.
- `public.record_daily_visit(uuid)`가 `public.daily_visits`에 기록합니다. 한국 시간 날짜와 UUID의 기본 키로 중복 요청·동시 요청도 하루 한 건만 저장합니다.
- `visit_date`, `visitor_id`, `first_visited_at` 세 컬럼만 사용합니다. 날짜와 최초 방문 시각은 DB에서 지정합니다.
- 익명·로그인 역할은 ID 삽입만 가능하며 기록 조회·수정·삭제 및 날짜 지정은 불가능합니다. RPC는 SECURITY INVOKER로 RLS를 유지합니다.
- 성공한 날짜만 브라우저에 캐시합니다. 실패하면 다음 페이지 방문·탭 재활성화·네트워크 복구 시 다시 시도합니다. 탭이 다음 날 다시 활성화되면 새 날짜로 기록합니다.
- localStorage가 차단된 브라우저는 집계하지 않습니다. 저장소 삭제, 시크릿 모드, 다른 기기/브라우저는 별도 방문자로 집계될 수 있습니다. 익명 집계이므로 봇이나 의도적인 가짜 ID 요청을 완전히 구분하지는 못합니다.
- GitHub Pages에 변경된 HTML 5개와 `visitor-tracking.js`가 배포된 시점부터 실제 방문을 수집합니다. DB 마이그레이션만 적용해서는 브라우저가 기록을 보내지 않습니다.

검증: `node scripts/test-visitor-tracking.cjs`

추후 날짜별 통계 확인용 SQL (관리 권한으로 실행):

```sql
select visit_date, count(*) as visitors
from public.daily_visits
group by visit_date
order by visit_date desc;
```
