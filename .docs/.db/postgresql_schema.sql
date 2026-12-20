-- ============================================================================
-- 0. 확장 모듈 및 공통 함수 설정
-- ============================================================================
-- 한글/다국어 부분 일치 검색(LIKE '%키워드%') 성능 최적화를 위한 pg_trgm 확장 활성화
CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- updated_at 컬럼 자동 갱신을 위한 공통 트리거 함수
CREATE OR REPLACE FUNCTION update_modified_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;


-- ============================================================================
-- 1. 회원 (users)
-- ============================================================================
CREATE TABLE users (
    id                  BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    email               VARCHAR(255)    NOT NULL,
    password_hash       VARCHAR(255)    NOT NULL,
    refresh_token_hash  VARCHAR(255)    NULL,
    nickname            VARCHAR(50)     NOT NULL,
    role                VARCHAR(20)     NOT NULL DEFAULT 'USER' CHECK (role IN ('USER', 'ADMIN')),
    profanity_filter_on BOOLEAN         NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uk_users_email UNIQUE (email),
    CONSTRAINT uk_users_nickname UNIQUE (nickname)
);

COMMENT ON TABLE users IS '회원 테이블';
COMMENT ON COLUMN users.role IS 'USER: 일반회원, ADMIN: 총 관리자(개발자)';
COMMENT ON COLUMN users.profanity_filter_on IS '개인별 욕설 자동 블라인드 설정 (기본 On)';


-- ============================================================================
-- 2. 갤러리 (galleries)
-- ============================================================================
CREATE TABLE galleries (
    id                   BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    slug                 VARCHAR(50)     NOT NULL,
    name                 VARCHAR(100)    NOT NULL,
    description          TEXT            NULL,
    owner_id             BIGINT          NULL,
    status               VARCHAR(20)     NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE', 'VACANT', 'CLOSED')),
    closed_at            TIMESTAMPTZ     NULL,
    popular_threshold    INT             NOT NULL DEFAULT 10,
    is_category_required BOOLEAN         NOT NULL DEFAULT FALSE,
    created_at           TIMESTAMPTZ     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uk_galleries_slug UNIQUE (slug),
    CONSTRAINT fk_galleries_owner FOREIGN KEY (owner_id) REFERENCES users (id) ON DELETE SET NULL ON UPDATE NO ACTION
);

-- 30일 경과 폐쇄 갤러리 배치 삭제용 부분 인덱스 (Partial Index)
CREATE INDEX idx_galleries_closed_batch ON galleries (closed_at) WHERE status = 'CLOSED';

COMMENT ON TABLE galleries IS '갤러리(게시판) 테이블';
COMMENT ON COLUMN galleries.status IS 'ACTIVE: 정상, VACANT: 방장 공석, CLOSED: 폐쇄';


-- ============================================================================
-- 3. 부방장 / 공통 방장 (gallery_managers)
-- ============================================================================
CREATE TABLE gallery_managers (
    id               BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    gallery_id       BIGINT          NOT NULL,
    user_id          BIGINT          NOT NULL,
    can_edit_gallery BOOLEAN         NOT NULL DEFAULT FALSE,
    can_manage_tags  BOOLEAN         NOT NULL DEFAULT TRUE,
    can_manage_posts BOOLEAN         NOT NULL DEFAULT TRUE,
    can_ban_users    BOOLEAN         NOT NULL DEFAULT TRUE,
    appointed_at     TIMESTAMPTZ     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uk_gallery_managers_gal_user UNIQUE (gallery_id, user_id),
    CONSTRAINT fk_gallery_managers_gallery FOREIGN KEY (gallery_id) REFERENCES galleries (id) ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT fk_gallery_managers_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE ON UPDATE NO ACTION
);

-- 방장 탈퇴 시 선임순(appointed_at ASC) 자동 승계 조회용 인덱스
CREATE INDEX idx_gallery_managers_succession ON gallery_managers (gallery_id, appointed_at ASC);

COMMENT ON TABLE gallery_managers IS '갤러리 부방장(공통 방장) 및 위임 권한 테이블';


-- ============================================================================
-- 4. 갤러리 내 유저 차단 (gallery_bans)
-- ============================================================================
CREATE TABLE gallery_bans (
    id         BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    gallery_id BIGINT          NOT NULL,
    user_id    BIGINT          NOT NULL,
    banned_by  BIGINT          NULL,
    reason     VARCHAR(255)    NULL,
    expired_at TIMESTAMPTZ     NULL,
    created_at TIMESTAMPTZ     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_gallery_bans_gallery FOREIGN KEY (gallery_id) REFERENCES galleries (id) ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT fk_gallery_bans_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT fk_gallery_bans_admin FOREIGN KEY (banned_by) REFERENCES users (id) ON DELETE SET NULL ON UPDATE NO ACTION
);

CREATE INDEX idx_gallery_bans_check ON gallery_bans (gallery_id, user_id, expired_at);

COMMENT ON TABLE gallery_bans IS '갤러리별 유저 활동 차단 테이블';


-- ============================================================================
-- 5. 갤러리별 카테고리 (gallery_categories)
-- ============================================================================
CREATE TABLE gallery_categories (
    id         BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    gallery_id BIGINT          NOT NULL,
    name       VARCHAR(30)     NOT NULL,
    sort_order INT             NOT NULL DEFAULT 0,
    CONSTRAINT uk_gallery_categories_gal_name UNIQUE (gallery_id, name),
    CONSTRAINT fk_gallery_categories_gallery FOREIGN KEY (gallery_id) REFERENCES galleries (id) ON DELETE CASCADE ON UPDATE NO ACTION
);

COMMENT ON TABLE gallery_categories IS '갤러리별 게시글 카테고리 테이블';


-- ============================================================================
-- 6. 갤러리 태그 - 기본/자유 이원화 (gallery_tags)
-- ============================================================================
CREATE TABLE gallery_tags (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    gallery_id  BIGINT          NOT NULL,
    name        VARCHAR(30)     NOT NULL,
    is_official BOOLEAN         NOT NULL DEFAULT FALSE,
    created_by  BIGINT          NULL,
    created_at  TIMESTAMPTZ     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uk_gallery_tags_gal_name UNIQUE (gallery_id, name),
    CONSTRAINT fk_gallery_tags_gallery FOREIGN KEY (gallery_id) REFERENCES galleries (id) ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT fk_gallery_tags_creator FOREIGN KEY (created_by) REFERENCES users (id) ON DELETE SET NULL ON UPDATE NO ACTION
);

CREATE INDEX idx_gallery_tags_official ON gallery_tags (gallery_id, is_official);

COMMENT ON TABLE gallery_tags IS '갤러리 태그 테이블 (기본/자유 이원화)';
COMMENT ON COLUMN gallery_tags.is_official IS 'TRUE: 방장/부방장 생성 기본 태그, FALSE: 일반 회원 자유 태그';


-- ============================================================================
-- 7. 게시글 (posts)
-- ============================================================================
CREATE TABLE posts (
    id            BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    gallery_id    BIGINT          NOT NULL,
    category_id   BIGINT          NULL,
    user_id       BIGINT          NOT NULL,
    title         VARCHAR(200)    NOT NULL,
    content       TEXT            NOT NULL,
    status        VARCHAR(20)     NOT NULL DEFAULT 'PUBLISHED' CHECK (status IN ('DRAFT', 'PUBLISHED')),
    is_notice     BOOLEAN         NOT NULL DEFAULT FALSE,
    is_blinded    BOOLEAN         NOT NULL DEFAULT FALSE,
    has_profanity BOOLEAN         NOT NULL DEFAULT FALSE,
    view_count    INT             NOT NULL DEFAULT 0,
    upvotes       INT             NOT NULL DEFAULT 0,
    downvotes     INT             NOT NULL DEFAULT 0,
    created_at    TIMESTAMPTZ     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at    TIMESTAMPTZ     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_posts_gallery FOREIGN KEY (gallery_id) REFERENCES galleries (id) ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT fk_posts_category FOREIGN KEY (category_id) REFERENCES gallery_categories (id) ON DELETE SET NULL ON UPDATE NO ACTION,
    CONSTRAINT fk_posts_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE ON UPDATE NO ACTION
);

-- 발행된(PUBLISHED) 글만 대상으로 하는 부분 인덱스 (목록/정렬 속도 극대화)
CREATE INDEX idx_posts_list_created ON posts (gallery_id, is_notice DESC, created_at DESC) WHERE status = 'PUBLISHED';
CREATE INDEX idx_posts_list_upvotes ON posts (gallery_id, upvotes DESC, created_at DESC) WHERE status = 'PUBLISHED';
CREATE INDEX idx_posts_list_views ON posts (gallery_id, view_count DESC, created_at DESC) WHERE status = 'PUBLISHED';
CREATE INDEX idx_posts_list_downvotes ON posts (gallery_id, downvotes DESC, created_at DESC) WHERE status = 'PUBLISHED';

-- 마이페이지: 내가 쓴 글 / 임시저장 조회용 인덱스
CREATE INDEX idx_posts_user_status ON posts (user_id, status, created_at DESC);

-- 한글 제목/내용 ILIKE 검색 최적화를 위한 GIN Trigram 인덱스
CREATE INDEX idx_posts_title_trgm ON posts USING GIN (title gin_trgm_ops);
CREATE INDEX idx_posts_content_trgm ON posts USING GIN (content gin_trgm_ops);

-- updated_at 자동 갱신 트리거 연결
CREATE TRIGGER trg_posts_updated_at
    BEFORE UPDATE ON posts
    FOR EACH ROW EXECUTE FUNCTION update_modified_column();

COMMENT ON TABLE posts IS '게시글 테이블';


-- ============================================================================
-- 8. 게시글-태그 매핑 N:M (post_tags)
-- ============================================================================
CREATE TABLE post_tags (
    post_id BIGINT NOT NULL,
    tag_id  BIGINT NOT NULL,
    PRIMARY KEY (post_id, tag_id),
    CONSTRAINT fk_post_tags_post FOREIGN KEY (post_id) REFERENCES posts (id) ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT fk_post_tags_tag FOREIGN KEY (tag_id) REFERENCES gallery_tags (id) ON DELETE CASCADE ON UPDATE NO ACTION
);

CREATE INDEX idx_post_tags_tag ON post_tags (tag_id, post_id);

COMMENT ON TABLE post_tags IS '게시글-태그 다대다 매핑 테이블';


-- ============================================================================
-- 9. 첨부파일 및 본문 이미지 (post_attachments)
-- ============================================================================
CREATE TABLE post_attachments (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    post_id         BIGINT          NULL,
    original_name   VARCHAR(255)    NOT NULL,
    stored_path     VARCHAR(500)    NOT NULL,
    file_type       VARCHAR(10)     NOT NULL CHECK (file_type IN ('TXT', 'PNG', 'JPEG', 'GIF')),
    file_size       BIGINT          NOT NULL,
    is_inline_image BOOLEAN         NOT NULL DEFAULT FALSE,
    CONSTRAINT fk_post_attachments_post FOREIGN KEY (post_id) REFERENCES posts (id) ON DELETE CASCADE ON UPDATE NO ACTION
);

CREATE INDEX idx_post_attachments_post ON post_attachments (post_id);

COMMENT ON TABLE post_attachments IS '게시글 첨부파일 및 이미지 테이블';
COMMENT ON COLUMN post_attachments.post_id IS '소속 게시글 ID (글 저장 전 선업로드 임시 등록 시 NULL, 저장 시 연결)';


-- ============================================================================
-- 10. 추천 / 비추천 - 회원당 1회 제한 (post_reactions)
-- ============================================================================
CREATE TABLE post_reactions (
    post_id    BIGINT      NOT NULL,
    user_id    BIGINT      NOT NULL,
    type       VARCHAR(10) NOT NULL CHECK (type IN ('UP', 'DOWN')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (post_id, user_id),
    CONSTRAINT fk_post_reactions_post FOREIGN KEY (post_id) REFERENCES posts (id) ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT fk_post_reactions_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE ON UPDATE NO ACTION
);

COMMENT ON TABLE post_reactions IS '게시글 추천/비추천 테이블 (1인 1회 제한)';


-- ============================================================================
-- 11. 북마크 / 스크랩 (post_scraps)
-- ============================================================================
CREATE TABLE post_scraps (
    user_id    BIGINT      NOT NULL,
    post_id    BIGINT      NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id, post_id),
    CONSTRAINT fk_post_scraps_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT fk_post_scraps_post FOREIGN KEY (post_id) REFERENCES posts (id) ON DELETE CASCADE ON UPDATE NO ACTION
);

CREATE INDEX idx_post_scraps_user_date ON post_scraps (user_id, created_at DESC);

COMMENT ON TABLE post_scraps IS '게시글 스크랩(북마크) 테이블';


-- ============================================================================
-- 12. 댓글 및 대댓글 (comments)
-- ============================================================================
CREATE TABLE comments (
    id            BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    post_id       BIGINT      NOT NULL,
    user_id       BIGINT      NOT NULL,
    parent_id     BIGINT      NULL,
    content       TEXT        NOT NULL,
    is_blinded    BOOLEAN     NOT NULL DEFAULT FALSE,
    has_profanity BOOLEAN     NOT NULL DEFAULT FALSE,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_comments_post FOREIGN KEY (post_id) REFERENCES posts (id) ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT fk_comments_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT fk_comments_parent FOREIGN KEY (parent_id) REFERENCES comments (id) ON DELETE CASCADE ON UPDATE NO ACTION
);

CREATE INDEX idx_comments_post_paging ON comments (post_id, created_at ASC);
CREATE INDEX idx_comments_user_paging ON comments (user_id, created_at DESC);

CREATE TRIGGER trg_comments_updated_at
    BEFORE UPDATE ON comments
    FOR EACH ROW EXECUTE FUNCTION update_modified_column();

COMMENT ON TABLE comments IS '댓글 및 대댓글 테이블';


-- ============================================================================
-- 13. 댓글 멘션 매핑 (comment_mentions)
-- ============================================================================
CREATE TABLE comment_mentions (
    id                BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    comment_id        BIGINT NOT NULL,
    mentioned_user_id BIGINT NOT NULL,
    CONSTRAINT uk_comment_mentions_unique UNIQUE (comment_id, mentioned_user_id),
    CONSTRAINT fk_comment_mentions_comment FOREIGN KEY (comment_id) REFERENCES comments (id) ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT fk_comment_mentions_user FOREIGN KEY (mentioned_user_id) REFERENCES users (id) ON DELETE CASCADE ON UPDATE NO ACTION
);

COMMENT ON TABLE comment_mentions IS '댓글 멘션 추적 테이블';


-- ============================================================================
-- 14. 신고 내역 (reports)
-- ============================================================================
CREATE TABLE reports (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    reporter_id BIGINT       NOT NULL,
    target_type VARCHAR(20)  NOT NULL CHECK (target_type IN ('POST', 'COMMENT')),
    target_id   BIGINT       NOT NULL,
    reason      VARCHAR(255) NOT NULL,
    status      VARCHAR(20)  NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'RESOLVED')),
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uk_reports_duplicate_check UNIQUE (reporter_id, target_type, target_id),
    CONSTRAINT fk_reports_reporter FOREIGN KEY (reporter_id) REFERENCES users (id) ON DELETE CASCADE ON UPDATE NO ACTION
);

CREATE INDEX idx_reports_target_count ON reports (target_type, target_id, status);

COMMENT ON TABLE reports IS '게시글 및 댓글 신고 내역 테이블';


-- ============================================================================
-- 15. 알림 (notifications)
-- ============================================================================
CREATE TABLE notifications (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    receiver_id BIGINT       NOT NULL,
    sender_id   BIGINT       NULL,
    type        VARCHAR(30)  NOT NULL CHECK (type IN ('NEW_COMMENT', 'NEW_REPLY', 'MENTION', 'REPORT_THRESHOLD')),
    target_url  VARCHAR(255) NOT NULL,
    is_read     BOOLEAN      NOT NULL DEFAULT FALSE,
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_notifications_receiver FOREIGN KEY (receiver_id) REFERENCES users (id) ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT fk_notifications_sender FOREIGN KEY (sender_id) REFERENCES users (id) ON DELETE CASCADE ON UPDATE NO ACTION
);

-- 읽지 않은 알림만 빠르게 카운트/조회하는 부분 인덱스
CREATE INDEX idx_notifications_unread ON notifications (receiver_id, created_at DESC) WHERE is_read = FALSE;

COMMENT ON TABLE notifications IS '사용자 및 관리자 알림 테이블';