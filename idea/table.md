# 데이터베이스 테이블 명세서

## 1. 핵심 설계 원칙 (정책 반영)

1. **회원 탈퇴 및 Hard Delete 정책:** `users` 레코드가 삭제될 때 해당 유저가 작성한 게시글(`posts`), 댓글(`comments`), 스크랩, 알림 등이 데이터베이스에서 물리적으로 즉시 삭제되도록 외래키에 `ON DELETE CASCADE`를 설정합니다.
2. **갤러리 상태 및 승계 보장:** 방장이 탈퇴하더라도 갤러리(`galleries`) 자체가 삭제되면 안 되므로, `galleries.owner_id`는 `NULL`을 허용하고 `ON DELETE SET NULL`로 설정합니다. (애플리케이션 계층에서 탈퇴 트랜잭션 시 부방장 승계 또는 `VACANT`/`CLOSED` 상태 전환 처리)
3. **태그 이원화 (`is_official`):** 갤러리별 태그 테이블(`gallery_tags`)에 공식 여부 플래그(`is_official`)와 생성자(`created_by`)를 두어, 방장/부방장이 만든 기본 태그와 일반 회원이 만든 자유 태그의 수정/삭제 권한을 명확히 분리합니다.

---

## 2. 엔티티 관계도 (ERD Overview)

- **사용자 및 권한:** `users` 1 ── N `gallery_managers` N ── 1 `galleries`
- **갤러리 설정:** `galleries` 1 ── N `gallery_categories` / `gallery_tags` / `gallery_bans`
- **게시글 핵심:** `galleries` 1 ── N `posts` 1 ── N `post_attachments`, `post_tags`, `post_reactions`, `post_scraps`
- **댓글 및 알림:** `posts` 1 ── N `comments` 1 ── N `comment_mentions` / `notifications` / `reports`

---

## 3. 상세 테이블 명세서

### ① 회원 및 갤러리 관리 영역

#### 1) `users` (회원)

| 컬럼명 | 타입 | 제약조건 | 설명 |
| --- | --- | --- | --- |
| `id` | `BIGINT` | `PK`, `AUTO_INCREMENT` | 회원 고유 ID |
| `email` | `VARCHAR(255)` | `UNIQUE`, `NOT NULL` | 로그인 아이디(이메일) |
| `password_hash` | `VARCHAR(255)` | `NOT NULL` | 암호화된 비밀번호 |
| `refresh_token_hash` | `VARCHAR(255)` | `NULL` | 해싱된 Refresh Token (로그아웃 시 `NULL`) |
| `nickname` | `VARCHAR(50)` | `UNIQUE`, `NOT NULL` | 닉네임 (멘션 식별자) |
| `role` | `ENUM` | `NOT NULL`, `DEFAULT 'USER'` | `'USER'`, `'ADMIN'` (총 관리자/개발자) |
| `profanity_filter_on` | `BOOLEAN` | `NOT NULL`, `DEFAULT TRUE` | 개인별 욕설 자동 블라인드 설정 (기본 On) |
| `created_at` | `DATETIME` | `NOT NULL` | 가입일시 |

#### 2) `galleries` (갤러리)

| 컬럼명 | 타입 | 제약조건 | 설명 |
| --- | --- | --- | --- |
| `id` | `BIGINT` | `PK`, `AUTO_INCREMENT` | 갤러리 고유 ID |
| `slug` | `VARCHAR(50)` | `UNIQUE`, `NOT NULL` | URL 공유용 고유 식별자 (예: `/g/coding`) |
| `name` | `VARCHAR(100)` | `NOT NULL` | 갤러리 이름 |
| `description` | `TEXT` | `NULL` | 갤러리 소개 및 태그 사용 규칙 안내 |
| `owner_id` | `BIGINT` | `FK (users.id)`, `NULL`, `ON DELETE SET NULL` | 현재 방장 ID (공석/폐쇄 시 NULL) |
| `status` | `ENUM` | `NOT NULL`, `DEFAULT 'ACTIVE'` | `'ACTIVE'`(정상), `'VACANT'`(방장 공석), `'CLOSED'`(폐쇄) |
| `closed_at` | `DATETIME` | `NULL` | 폐쇄 전환 시점 (30일 경과 배치 삭제 기준) |
| `popular_threshold` | `INT` | `NOT NULL`, `DEFAULT 10` | 개념글(인기글) 전환 추천수 기준 컷 |
| `is_category_required` | `BOOLEAN` | `NOT NULL`, `DEFAULT FALSE` | 글 작성 시 카테고리 선택 필수 여부 |
| `created_at` | `DATETIME` | `NOT NULL` | 개설일시 |

#### 3) `gallery_managers` (부방장 / 공통 방장 및 위임 이력)

> **설계 포인트:** `appointed_at` 오름차순(`ASC`)으로 조회하면 방장 탈퇴 시 가장 먼저 들어온 순서대로 자동 승계할 수 있습니다.

| 컬럼명 | 타입 | 제약조건 | 설명 |
| --- | --- | --- | --- |
| `id` | `BIGINT` | `PK`, `AUTO_INCREMENT` | 매니저 고유 ID |
| `gallery_id` | `BIGINT` | `FK (galleries.id)`, `NOT NULL`, `ON DELETE CASCADE` | 대상 갤러리 |
| `user_id` | `BIGINT` | `FK (users.id)`, `NOT NULL`, `ON DELETE CASCADE` | 임명된 회원 (탈퇴 시 자동 제거) |
| `can_edit_gallery` | `BOOLEAN` | `NOT NULL`, `DEFAULT FALSE` | 갤러리 설정 수정 권한 |
| `can_manage_tags` | `BOOLEAN` | `NOT NULL`, `DEFAULT TRUE` | 기본 태그 추가/수정/삭제 권한 |
| `can_manage_posts` | `BOOLEAN` | `NOT NULL`, `DEFAULT TRUE` | 공지 고정 및 타인 글/댓글 블라인드 권한 |
| `can_ban_users` | `BOOLEAN` | `NOT NULL`, `DEFAULT TRUE` | 갤러리 내 유저 차단 권한 |
| `appointed_at` | `DATETIME` | `NOT NULL` | 권한 부여 일시 (자동 승계 우선순위 기준) |

#### 4) `gallery_bans` (갤러리 내 유저 차단)

| 컬럼명 | 타입 | 제약조건 | 설명 |
| --- | --- | --- | --- |
| `id` | `BIGINT` | `PK`, `AUTO_INCREMENT` | 차단 고유 ID |
| `gallery_id` | `BIGINT` | `FK (galleries.id)`, `NOT NULL`, `ON DELETE CASCADE` | 차단된 갤러리 |
| `user_id` | `BIGINT` | `FK (users.id)`, `NOT NULL`, `ON DELETE CASCADE` | 차단 대상 회원 |
| `banned_by` | `BIGINT` | `FK (users.id)`, `NULL`, `ON DELETE SET NULL` | 차단 실행 관리자 |
| `reason` | `VARCHAR(255)` | `NULL` | 차단 사유 |
| `expired_at` | `DATETIME` | `NULL` | 차단 만료일 (NULL일 경우 영구 차단) |
| `created_at` | `DATETIME` | `NOT NULL` | 차단 일시 |

---

### ② 카테고리 및 태그 영역

#### 5) `gallery_categories` (갤러리별 카테고리)

| 컬럼명 | 타입 | 제약조건 | 설명 |
| --- | --- | --- | --- |
| `id` | `BIGINT` | `PK`, `AUTO_INCREMENT` | 카테고리 고유 ID |
| `gallery_id` | `BIGINT` | `FK (galleries.id)`, `NOT NULL`, `ON DELETE CASCADE` | 소속 갤러리 |
| `name` | `VARCHAR(30)` | `NOT NULL` | 카테고리명 (예: 일반, 질문, 정보) |
| `sort_order` | `INT` | `NOT NULL`, `DEFAULT 0` | 노출 순서 |

#### 6) `gallery_tags` (갤러리 태그 — 기본/자유 이원화)

> **설계 포인트:** `(gallery_id, name)`에 복합 `UNIQUE` 인덱스를 걸어 겹치지 않는 태그만 생성되도록 DB 레벨에서 보장합니다.

| 컬럼명 | 타입 | 제약조건 | 설명 |
| --- | --- | --- | --- |
| `id` | `BIGINT` | `PK`, `AUTO_INCREMENT` | 태그 고유 ID |
| `gallery_id` | `BIGINT` | `FK (galleries.id)`, `NOT NULL`, `ON DELETE CASCADE` | 소속 갤러리 |
| `name` | `VARCHAR(30)` | `NOT NULL` | 태그명 (갤러리 내 중복 불가) |
| `is_official` | `BOOLEAN` | `NOT NULL`, `DEFAULT FALSE` | `TRUE`: 방장/부방장 생성 기본 태그 / `FALSE`: 일반 회원 자유 태그 |
| `created_by` | `BIGINT` | `FK (users.id)`, `NULL`, `ON DELETE SET NULL` | 최초 생성자 (생성자 탈퇴 시에도 태그는 보존) |
| `created_at` | `DATETIME` | `NOT NULL` | 생성일시 |

---

### ③ 게시글, 첨부파일, 반응, 스크랩 영역

#### 7) `posts` (게시글)

| 컬럼명 | 타입 | 제약조건 | 설명 |
| --- | --- | --- | --- |
| `id` | `BIGINT` | `PK`, `AUTO_INCREMENT` | 게시글 고유 ID |
| `gallery_id` | `BIGINT` | `FK (galleries.id)`, `NOT NULL`, `ON DELETE CASCADE` | 소속 갤러리 |
| `category_id` | `BIGINT` | `FK (gallery_categories.id)`, `NULL`, `ON DELETE SET NULL` | 선택 카테고리 (카테고리 삭제 시 미분류 전환) |
| `user_id` | `BIGINT` | `FK (users.id)`, `NOT NULL`, `ON DELETE CASCADE` | 작성자 (탈퇴 시 글 완전 삭제) |
| `title` | `VARCHAR(200)` | `NOT NULL` | 글 제목 (멘션 파싱 제외 대상) |
| `content` | `MEDIUMTEXT` | `NOT NULL` | Sanitizer 처리된 HTML 본문 |
| `status` | `ENUM` | `NOT NULL`, `DEFAULT 'PUBLISHED'` | `'DRAFT'`(임시저장), `'PUBLISHED'`(발행됨) |
| `is_notice` | `BOOLEAN` | `NOT NULL`, `DEFAULT FALSE` | 공지사항 상단 고정 여부 |
| `is_blinded` | `BOOLEAN` | `NOT NULL`, `DEFAULT FALSE` | 수동 블라인드 여부 (작성자 또는 관리자) |
| `has_profanity` | `BOOLEAN` | `NOT NULL`, `DEFAULT FALSE` | 욕설 감지 플래그 (개인별 필터링 렌더링 기준) |
| `view_count` | `INT` | `NOT NULL`, `DEFAULT 0` | 조회수 |
| `upvotes` | `INT` | `NOT NULL`, `DEFAULT 0` | 추천수 (정렬 성능용 반정규화 컬럼) |
| `downvotes` | `INT` | `NOT NULL`, `DEFAULT 0` | 비추천수 (정렬 성능용 반정규화 컬럼) |
| `created_at` | `DATETIME` | `NOT NULL` | 작성일시 |
| `updated_at` | `DATETIME` | `NOT NULL` | 수정일시 |

#### 8) `post_tags` (게시글-태그 매핑 N:M)

| 컬럼명 | 타입 | 제약조건 | 설명 |
| --- | --- | --- | --- |
| `post_id` | `BIGINT` | `PK`, `FK (posts.id)`, `ON DELETE CASCADE` | 게시글 ID |
| `tag_id` | `BIGINT` | `PK`, `FK (gallery_tags.id)`, `ON DELETE CASCADE` | 태그 ID (기본 태그 삭제 시 매핑 자동 해제) |

#### 9) `post_attachments` (첨부파일 및 본문 이미지)

| 컬럼명 | 타입 | 제약조건 | 설명 |
| --- | --- | --- | --- |
| `id` | `BIGINT` | `PK`, `AUTO_INCREMENT` | 파일 고유 ID |
| `post_id` | `BIGINT` | `FK (posts.id)`, `NULL`, `ON DELETE CASCADE` | 소속 게시글 (글 삭제 시 메타데이터 삭제) |
| `original_name` | `VARCHAR(255)` | `NOT NULL` | 원본 파일명 |
| `stored_path` | `VARCHAR(500)` | `NOT NULL` | 서버/S3 저장 경로 |
| `file_type` | `ENUM` | `NOT NULL` | `'TXT'`, `'PNG'`, `'JPEG'`, `'GIF'` |
| `file_size` | `BIGINT` | `NOT NULL` | 파일 크기 (Bytes) |
| `is_inline_image` | `BOOLEAN` | `NOT NULL`, `DEFAULT FALSE` | 본문 삽입 이미지 여부 (`FALSE`면 하단 첨부파일) |

#### 10) `post_reactions` (추천 / 비추천 — 회원당 1회 제한)

| 컬럼명 | 타입 | 제약조건 | 설명 |
| --- | --- | --- | --- |
| `post_id` | `BIGINT` | `PK`, `FK (posts.id)`, `ON DELETE CASCADE` | 대상 게시글 |
| `user_id` | `BIGINT` | `PK`, `FK (users.id)`, `ON DELETE CASCADE` | 투표한 회원 (복합 PK로 1인 1회 강제) |
| `type` | `ENUM` | `NOT NULL` | `'UP'`(추천), `'DOWN'`(비추천) |
| `created_at` | `DATETIME` | `NOT NULL` | 투표일시 |

#### 11) `post_scraps` (북마크 / 스크랩)

| 컬럼명 | 타입 | 제약조건 | 설명 |
| --- | --- | --- | --- |
| `user_id` | `BIGINT` | `PK`, `FK (users.id)`, `ON DELETE CASCADE` | 스크랩한 회원 |
| `post_id` | `BIGINT` | `PK`, `FK (posts.id)`, `ON DELETE CASCADE` | 스크랩된 게시글 |
| `created_at` | `DATETIME` | `NOT NULL` | 스크랩 일시 |

---

### ④ 댓글, 멘션, 신고, 알림 영역

#### 12) `comments` (댓글 및 대댓글)

> **설계 포인트:** UI는 평면화된 대댓글 형태이지만, 알림 발송 및 데이터 추적을 위해 `parent_id`로 원댓글 참조를 유지합니다.

| 컬럼명 | 타입 | 제약조건 | 설명 |
| --- | --- | --- | --- |
| `id` | `BIGINT` | `PK`, `AUTO_INCREMENT` | 댓글 고유 ID |
| `post_id` | `BIGINT` | `FK (posts.id)`, `NOT NULL`, `ON DELETE CASCADE` | 소속 게시글 |
| `user_id` | `BIGINT` | `FK (users.id)`, `NOT NULL`, `ON DELETE CASCADE` | 작성자 (탈퇴 시 댓글 완전 삭제) |
| `parent_id` | `BIGINT` | `FK (comments.id)`, `NULL`, `ON DELETE CASCADE` | 대댓글일 경우 부모 댓글 ID (부모 삭제 시 함께 삭제) |
| `content` | `TEXT` | `NOT NULL` | 댓글 내용 (`@닉네임` 포함) |
| `is_blinded` | `BOOLEAN` | `NOT NULL`, `DEFAULT FALSE` | 수동 블라인드 여부 (게시글 작성자 또는 관리자) |
| `has_profanity` | `BOOLEAN` | `NOT NULL`, `DEFAULT FALSE` | 욕설 감지 플래그 |
| `created_at` | `DATETIME` | `NOT NULL` | 작성일시 |
| `updated_at` | `DATETIME` | `NOT NULL` | 수정일시 |

#### 13) `comment_mentions` (댓글 멘션 매핑)

| 컬럼명 | 타입 | 제약조건 | 설명 |
| --- | --- | --- | --- |
| `id` | `BIGINT` | `PK`, `AUTO_INCREMENT` | 멘션 고유 ID |
| `comment_id` | `BIGINT` | `FK (comments.id)`, `NOT NULL`, `ON DELETE CASCADE` | 멘션이 작성된 댓글 |
| `mentioned_user_id` | `BIGINT` | `FK (users.id)`, `NOT NULL`, `ON DELETE CASCADE` | `@멘션` 당한 대상 회원 |

#### 14) `reports` (신고 내역)

| 컬럼명 | 타입 | 제약조건 | 설명 |
| --- | --- | --- | --- |
| `id` | `BIGINT` | `PK`, `AUTO_INCREMENT` | 신고 고유 ID |
| `reporter_id` | `BIGINT` | `FK (users.id)`, `NOT NULL`, `ON DELETE CASCADE` | 신고자 |
| `target_type` | `ENUM` | `NOT NULL` | `'POST'`(게시글), `'COMMENT'`(댓글) |
| `target_id` | `BIGINT` | `NOT NULL` | 대상 게시글 또는 댓글 ID |
| `reason` | `VARCHAR(255)` | `NOT NULL` | 신고 사유 |
| `status` | `ENUM` | `NOT NULL`, `DEFAULT 'PENDING'` | `'PENDING'`(대기), `'RESOLVED'`(처리완료) |
| `created_at` | `DATETIME` | `NOT NULL` | 신고일시 |

#### 15) `notifications` (알림)

| 컬럼명 | 타입 | 제약조건 | 설명 |
| --- | --- | --- | --- |
| `id` | `BIGINT` | `PK`, `AUTO_INCREMENT` | 알림 고유 ID |
| `receiver_id` | `BIGINT` | `FK (users.id)`, `NOT NULL`, `ON DELETE CASCADE` | 알림 수신자 |
| `sender_id` | `BIGINT` | `FK (users.id)`, `NULL`, `ON DELETE CASCADE` | 알림 유발자 (탈퇴 시 알림도 함께 삭제) |
| `type` | `ENUM` | `NOT NULL` | `'NEW_COMMENT'`, `'NEW_REPLY'`, `'MENTION'`, `'REPORT_THRESHOLD'` |
| `target_url` | `VARCHAR(255)` | `NOT NULL` | 클릭 시 이동할 게시글/댓글 앵커 URL |
| `is_read` | `BOOLEAN` | `NOT NULL`, `DEFAULT FALSE` | 읽음 여부 |
| `created_at` | `DATETIME` | `NOT NULL` | 알림 생성일시 |

---

## 4. 핵심 비즈니스 로직 트랜잭션 가이드

DB 구조와 함께 백엔드 코드에서 반드시 트랜잭션으로 묶어야 할 3가지 핵심 로직입니다.

1. **회원 탈퇴 트랜잭션:**
   - 탈퇴 요청 회원이 `owner_id`로 등록된 갤러리 목록을 먼저 조회합니다.
   - 각 갤러리에 대해 `gallery_managers`에서 `appointed_at ASC` 기준 첫 번째 부방장을 찾아 `galleries.owner_id`를 업데이트하고 해당 매니저 레코드를 삭제합니다.
   - 부방장이 없다면 해당 갤러리의 `posts` 개수(탈퇴할 회원의 글 제외)를 확인하여 1개 이상이면 `status = 'VACANT'`, 0개면 `status = 'CLOSED'`, `closed_at = NOW()`로 변경합니다.
   - 마지막으로 `users` 테이블에서 해당 회원을 `DELETE` 하면 `ON DELETE CASCADE`에 의해 회원의 모든 글·댓글·스크랩이 물리 삭제됩니다.
2. **방장 공석(`VACANT`) 갤러리 신청 로직:**
   - `status = 'VACANT'`인 갤러리에 일반 회원이 방장 신청 시, 동시성 이슈(따닥 클릭)를 막기 위해 `SELECT ... FOR UPDATE` 비관적 락을 걸고 `owner_id`를 신청자로 채운 뒤 `status = 'ACTIVE'`로 변경합니다.
3. **고아 파일(Orphan File) 정리:**
   - 게시글 삭제나 회원 탈퇴 시 DB의 `post_attachments` 행은 `CASCADE`로 지워지지만, 실제 디스크/S3의 물리 파일은 삭제 이벤트를 발행하거나 야간 배치 작업으로 비교 후 삭제해야 스토리지 누수를 막을 수 있습니다.
