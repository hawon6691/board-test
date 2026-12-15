# 백엔드 REST API 명세서

앞서 확정된 최종 기능 명세서와 PostgreSQL 스키마를 1:1로 매핑한 백엔드 REST API 엔드포인트 명세서 및 권한·비즈니스 검증 로직 가이드입니다.

---

## 1. 인증 및 권한 검증 체계 (Middleware & Guards)

API 요청이 들어올 때 라우터/컨트롤러 진입 전후로 다음 5단계 권한 가드를 조합하여 검증합니다.

| 가드 코드 | 대상 역할 | 검증 조건 (PostgreSQL 기준) |
| --- | --- | --- |
| `Public` | 누구나 (비회원 포함) | 인증 토큰 불필요 (`GET` 조회 전용) |
| `Auth` | 로그인한 회원 | 유효한 JWT/세션 존재 (`users.id` 확인) |
| `NotBanned` | 갤러리 활동 가능 회원 | `Auth` + `gallery_bans`에서 `expired_at IS NULL OR expired_at > NOW()` 레코드 미존재 |
| `GalAdmin` | 갤러리 방장 / 부방장 | `galleries.owner_id = user.id` OR `gallery_managers` 내 해당 세부 권한(`can_* = TRUE`) 보유 |
| `GalOwner` | 오직 갤러리 방장 | `galleries.owner_id = user.id` (카테고리 관리, 부방장 임명, 방장 위임 전용) |
| `SysAdmin` | 게시판 총 관리자(개발자) | `users.role = 'ADMIN'` |

---

## 2. 도메인별 REST API 엔드포인트 명세

### ① 인증 및 회원 관리 (`/api/auth`, `/api/users`)

| Method | Endpoint | 권한 | 주요 요청 파라미터 / 바디 | 핵심 처리 및 검증 로직 |
| --- | --- | --- | --- | --- |
| `POST` | `/api/auth/signup` | `Public` | `email`, `password`, `nickname` | 이메일·닉네임 중복 검증, 비밀번호 해싱(`bcrypt`/`argon2`) 후 `users` 생성 |
| `POST` | `/api/auth/login` | `Public` | `email`, `password` | 자격 검증 후 Access/Refresh Token 발급 |
| `POST` | `/api/auth/logout` | `Auth` | `-` | 토큰 무효화(블랙리스트 또는 Refresh Token 삭제) |
| `DELETE` | `/api/users/me` | `Auth` | `password` (재확인) | **[중요 트랜잭션]** ① 소유 갤러리 조회 → 선임순 부방장 승계 또는 `VACANT`/`CLOSED` 전환 ② `users` 삭제(`CASCADE`로 글·댓글·스크랩·알림 물리 삭제) |
| `PATCH` | `/api/users/me` | `Auth` | `nickname`, `password`, `profanityFilterOn` | 닉네임 중복 검사, 개인별 욕설 자동 블라인드 On/Off 설정 변경 |
| `GET` | `/api/users/me/posts` | `Auth` | `?status=PUBLISHED\|DRAFT&page=1` | 내 작성 글 및 임시저장 글 목록 페이징 조회 |
| `GET` | `/api/users/me/comments` | `Auth` | `?page=1` | 내가 작성한 댓글/대댓글 목록 페이징 조회 |
| `GET` | `/api/users/me/scraps` | `Auth` | `?page=1` | 내가 스크랩(북마크)한 게시글 목록 페이징 조회 |

---

### ② 갤러리, 역할 위임, 차단 관리 (`/api/galleries`)

| Method | Endpoint | 권한 | 주요 요청 파라미터 / 바디 | 핵심 처리 및 검증 로직 |
| --- | --- | --- | --- | --- |
| `GET` | `/api/galleries` | `Public` | `?status=ACTIVE\|VACANT&page=1` | 활성 및 방장 공석 갤러리 목록 조회 (`CLOSED` 제외) |
| `POST` | `/api/galleries` | `Auth` | `slug`, `name`, `description` | `slug` 중복 검사 후 갤러리 생성, `owner_id`를 생성자로 설정 |
| `GET` | `/api/galleries/:slug` | `Public` | `-` | 갤러리 상세 정보, 방장/부방장 목록, 카테고리 및 기본 태그 목록 반환 |
| `PATCH` | `/api/galleries/:slug` | `GalAdmin` | `name`, `description`, `popularThreshold`, `isCategoryRequired` | 방장이거나 `can_edit_gallery = TRUE`인 부방장만 수정 가능 |
| `POST` | `/api/galleries/:slug/claim` | `Auth` | `-` | **[방장 공석 신청]** `status = 'VACANT'` 확인 후 `FOR UPDATE` 락을 걸어 선착순 1명에게 `owner_id` 부여 및 `ACTIVE` 전환 |
| `POST` | `/api/galleries/:slug/delegate` | `GalOwner` | `targetUserId` | 기존 방장이 특정 회원에게 `owner_id` 직접 위임 |
| `POST` | `/api/galleries/:slug/managers` | `GalOwner` | `userId`, `canEditGallery`, `canManageTags`, `canManagePosts`, `canBanUsers` | 부방장(공통 방장) 임명 및 세부 권한 부여 (`appointed_at` 기록) |
| `PATCH` | `/api/galleries/:slug/managers/:userId` | `GalOwner` | 세부 권한 boolean 값들 | 부방장 권한 수정 |
| `DELETE` | `/api/galleries/:slug/managers/:userId` | `GalOwner` | `-` | 부방장 해임 |
| `POST` | `/api/galleries/:slug/bans` | `GalAdmin` | `userId`, `reason`, `expiredAt` | `can_ban_users` 권한 검증. 방장 본인은 차단 불가 |
| `DELETE` | `/api/galleries/:slug/bans/:userId` | `GalAdmin` | `-` | 갤러리 내 유저 차단 조기 해제 |
| `DELETE` | `/api/admin/galleries/:slug` | `SysAdmin` | `-` | 총 관리자(개발자) 권한으로 폐쇄된 갤러리 유예기간(30일) 없이 즉시 삭제 |

---

### ③ 카테고리 및 태그 관리 (`/api/galleries/:slug/categories`, `.../tags`)

| Method | Endpoint | 권한 | 주요 요청 파라미터 / 바디 | 핵심 처리 및 검증 로직 |
| --- | --- | --- | --- | --- |
| `POST` | `/api/galleries/:slug/categories` | `GalOwner` | `name`, `sortOrder` | 오직 갤러리 방장만 카테고리 생성 가능 |
| `PATCH` | `/api/galleries/:slug/categories/:id` | `GalOwner` | `name`, `sortOrder` | 카테고리명 및 정렬 순서 수정 |
| `DELETE` | `/api/galleries/:slug/categories/:id` | `GalOwner` | `-` | 카테고리 삭제 (소속 게시글은 `ON DELETE SET NULL`로 미분류 처리) |
| `POST` | `/api/galleries/:slug/tags` | `GalAdmin` | `name` | `can_manage_tags` 권한 검증 후 `is_official = TRUE`(기본 태그)로 생성 |
| `PATCH` | `/api/galleries/:slug/tags/:id` | `GalAdmin` | `name` | 갤러리 기본 태그 이름 수정 |
| `DELETE` | `/api/galleries/:slug/tags/:id` | `GalAdmin` | `-` | 갤러리 기본 태그 삭제 (`post_tags` 매핑 자동 해제) |

---

### ④ 게시글, 검색, 첨부파일, 반응 (`/api/galleries/:slug/posts`, `/api/posts`)

| Method | Endpoint | 권한 | 주요 요청 파라미터 / 바디 | 핵심 처리 및 검증 로직 |
| --- | --- | --- | --- | --- |
| `GET` | `/api/galleries/:slug/posts` | `Public` | `?page=1&size=20&sort=latest\|oldest\|views\|upvotes\|downvotes&tab=all\|popular&categoryId=&tag=&searchType=title\|content\|title_content&keyword=` | `status = 'PUBLISHED'` 글만 조회. 공지(`is_notice = TRUE`) 상단 고정, `tab=popular`일 때 `upvotes >= popular_threshold` 필터링, 태그 및 `pg_trgm` 복합 검색 적용 |
| `POST` | `/api/galleries/:slug/posts` | `NotBanned` | `categoryId`, `title`, `content`, `status` (`PUBLISHED\|DRAFT`), `tags[]`, `attachmentIds[]` | 1) 갤러리 `CLOSED` 상태면 작성 불가<br>2) `is_category_required` 체크<br>3) 본문 HTML Sanitizer 적용 및 욕설 감지(`has_profanity` 세팅)<br>4) 제목·본문 내 `@멘션` 파싱 미수행<br>5) `tags[]` 중 없는 태그는 `is_official = FALSE` 자유 태그로 자동 생성 후 매핑 |
| `GET` | `/api/posts/:postId` | `Public` | `-` | 1) Redis/쿠키 기반 중복 조회수 증가 방지 후 `view_count + 1`<br>2) 조회자의 `profanity_filter_on` 설정에 따라 `has_profanity = TRUE` 또는 `is_blinded = TRUE`일 때 본문 마스킹 응답 반환 |
| `PATCH` | `/api/posts/:postId` | `NotBanned` | `categoryId`, `title`, `content`, `status`, `tags[]` | 작성자 본인(`post.user_id == user.id`) 검증 후 수정 및 HTML Sanitize 재적용 |
| `DELETE` | `/api/posts/:postId` | `Auth` | `-` | 작성자 본인 또는 `can_manage_posts` 관리자 검증. 삭제 시 스토리지(S3) 물리 파일 비동기 삭제 이벤트 발행 |
| `PATCH` | `/api/posts/:postId/notice` | `GalAdmin` | `isNotice` (`boolean`) | 공지사항 상단 고정/해제 |
| `PATCH` | `/api/posts/:postId/blind` | `Auth` | `isBlinded` (`boolean`) | 게시글 작성자 본인 또는 `can_manage_posts` 관리자만 수동 블라인드 처리 가능 |
| `POST` | `/api/posts/:postId/reactions` | `NotBanned` | `type` (`UP \| DOWN`) | `post_reactions` 조회 후 미투표 시 삽입 및 `upvotes`/`downvotes` + 1, 동일 타입 재요청 시 취소(-1), 다른 타입 요청 시 전환 |
| `POST` | `/api/posts/:postId/scrap` | `Auth` | `-` | `post_scraps` 토글(스크랩 추가/해제) |
| `POST` | `/api/attachments` | `Auth` | `multipart/form-data` (`file`, `isInlineImage`) | 확장자(`txt`, `png`, `jpeg`, `gif`), MIME 타입, 용량 검증 후 스토리지 업로드 및 `post_attachments` 임시 등록(글 저장 시 `post_id` 연결) |

---

### ⑤ 댓글 및 대댓글 (`/api/posts/:postId/comments`, `/api/comments`)

| Method | Endpoint | 권한 | 주요 요청 파라미터 / 바디 | 핵심 처리 및 검증 로직 |
| --- | --- | --- | --- | --- |
| `GET` | `/api/posts/:postId/comments` | `Public` | `?page=1&size=30` | `created_at ASC` 기준 평면 대댓글 목록 페이징 조회. 조회자의 `profanity_filter_on` 및 `is_blinded`에 따라 내용 마스킹 |
| `POST` | `/api/posts/:postId/comments` | `NotBanned` | `parentId` (optional), `content` | 1) 욕설 감지(`has_profanity` 세팅)<br>2) `content`에서 `@닉네임` 정규식 추출 → 유효한 회원일 시 `comment_mentions` 저장<br>3) 알림 발송: 게시글 작성자(`NEW_COMMENT`), 부모 댓글 작성자(`NEW_REPLY`), 멘션 대상자(`MENTION`) — 단, 본인에게 중복 알림 제외 |
| `PATCH` | `/api/comments/:commentId` | `NotBanned` | `content` | 댓글 작성자 본인 검증 후 수정 및 멘션 재파싱 |
| `DELETE` | `/api/comments/:commentId` | `Auth` | `-` | 댓글 작성자 본인 또는 `can_manage_posts` 관리자 검증. DB에서 완전 삭제(Hard Delete) |
| `PATCH` | `/api/comments/:commentId/blind` | `Auth` | `isBlinded` (`boolean`) | **[핵심 권한]** ① 댓글 작성자 본인, ② 해당 게시글 작성자(`post.user_id == user.id`), ③ `can_manage_posts` 관리자 중 하나일 때 블라인드 허용 |

---

### ⑥ 신고 및 알림 (`/api/reports`, `/api/notifications`)

| Method | Endpoint | 권한 | 주요 요청 파라미터 / 바디 | 핵심 처리 및 검증 로직 |
| --- | --- | --- | --- | --- |
| `POST` | `/api/reports` | `Auth` | `targetType` (`POST\|COMMENT`), `targetId`, `reason` | 중복 신고 검증(`uk_reports_duplicate_check`). 동일 대상의 `PENDING` 신고 건수가 임계치(예: 5회) 도달 시 해당 갤러리 방장 및 부방장 전원에게 `REPORT_THRESHOLD` 알림 생성 |
| `GET` | `/api/notifications` | `Auth` | `?isRead=false&page=1` | 로그인 사용자의 알림 목록 및 미확인 알림 총개수 반환 |
| `PATCH` | `/api/notifications/:id/read` | `Auth` | `-` | 특정 알림 읽음 처리(`is_read = TRUE`) |
| `PATCH` | `/api/notifications/read-all` | `Auth` | `-` | 내 모든 미확인 알림 일괄 읽음 처리 |

---

## 3. 백그라운드 배치(Batch) 스케줄러 명세

API 외에 서버 내부에서 주기적으로 실행해야 할 2가지 스케줄러입니다.

1. **폐쇄 갤러리 영구 삭제 스케줄러 (매일 자정 00:00 실행):**
   - `SELECT id FROM galleries WHERE status = 'CLOSED' AND closed_at <= NOW() - INTERVAL '30 days'` 조회 후 삭제 실행 (`CASCADE`로 하위 메타데이터 일괄 정리).
2. **고아 첨부파일(Orphan File) 정리 스케줄러 (매일 새벽 03:00 실행):**
   - 글 작성 중 업로드만 하고 발행하지 않고 이탈했거나, 게시글/회원 삭제로 DB의 `post_attachments`에서 사라진 파일 경로를 스토리지(S3/로컬 디스크)와 대조하여 물리 삭제.
