-- ============================================================================
-- Schema, Extension, Trigger, Index, and Foreign Key Verification Script
-- Safely executes inside a transaction and rolls back test data at the end.
-- ============================================================================

BEGIN;

DO $$
DECLARE
    v_ext_count               INT;
    v_table_count             INT;
    v_fn_count                INT;
    v_trigger_count           INT;
    v_owner_id                BIGINT;
    v_member_id               BIGINT;
    v_survivor_id             BIGINT;
    v_gallery_id              BIGINT;
    v_post_id                 BIGINT;
    v_comment_id              BIGINT;
    v_survivor_post_id        BIGINT;
    v_survivor_comment_id     BIGINT;
    v_sent_notification_id    BIGINT;
    v_temp_attachment_id      BIGINT;
    v_linked_attachment_id    BIGINT;
    v_old_updated_at          TIMESTAMPTZ;
    v_new_updated_at          TIMESTAMPTZ;
    v_old_comment_updated_at  TIMESTAMPTZ;
    v_new_comment_updated_at  TIMESTAMPTZ;
    v_gallery_owner_after     BIGINT;
    v_gallery_exists          INT;
    v_survivor_post_exists    INT;
    v_survivor_comment_exists INT;
    v_temp_attachment_exists  INT;
    v_linked_attachment_count INT;
    v_member_posts            INT;
    v_member_comments         INT;
    v_member_reactions        INT;
    v_member_scraps           INT;
    v_member_reports          INT;
    v_member_notifications    INT;
    v_member_sent_notis       INT;
    v_member_mentions         INT;
BEGIN
    -- 1. pg_trgm 확장 모듈 활성화 검증
    SELECT COUNT(*) INTO v_ext_count
    FROM pg_extension
    WHERE extname = 'pg_trgm';

    IF v_ext_count <> 1 THEN
        RAISE EXCEPTION 'pg_trgm extension is not enabled';
    END IF;

    -- 2. 전체 15개 테이블 존재 검증
    SELECT COUNT(*) INTO v_table_count
    FROM information_schema.tables
    WHERE table_schema = 'public'
      AND table_type = 'BASE TABLE'
      AND table_name IN (
          'users',
          'galleries',
          'gallery_managers',
          'gallery_bans',
          'gallery_categories',
          'gallery_tags',
          'posts',
          'post_tags',
          'post_attachments',
          'post_reactions',
          'post_scraps',
          'comments',
          'comment_mentions',
          'reports',
          'notifications'
      );

    IF v_table_count <> 15 THEN
        RAISE EXCEPTION 'Expected 15 tables in public schema, found %', v_table_count;
    END IF;

    -- 3. update_modified_column 함수 및 트리거 존재 검증
    SELECT COUNT(*) INTO v_fn_count
    FROM pg_proc
    WHERE proname = 'update_modified_column';

    IF v_fn_count < 1 THEN
        RAISE EXCEPTION 'Function update_modified_column() does not exist';
    END IF;

    SELECT COUNT(*) INTO v_trigger_count
    FROM information_schema.triggers
    WHERE trigger_schema = 'public'
      AND trigger_name IN ('trg_posts_updated_at', 'trg_comments_updated_at');

    IF v_trigger_count <> 2 THEN
        RAISE EXCEPTION 'Expected 2 updated_at triggers (trg_posts_updated_at, trg_comments_updated_at), found %', v_trigger_count;
    END IF;

    -- 4. 트리거 동작 및 ON DELETE CASCADE / SET NULL 기능 검증
    INSERT INTO users (email, password_hash, nickname)
    VALUES ('__verify_owner@example.com', 'hashed_pw', '__verify_owner')
    RETURNING id INTO v_owner_id;

    INSERT INTO users (email, password_hash, nickname)
    VALUES ('__verify_member@example.com', 'hashed_pw', '__verify_member')
    RETURNING id INTO v_member_id;

    INSERT INTO users (email, password_hash, nickname)
    VALUES ('__verify_survivor@example.com', 'hashed_pw', '__verify_survivor')
    RETURNING id INTO v_survivor_id;

    INSERT INTO galleries (slug, name, owner_id)
    VALUES ('__verify-gallery', 'Verify Gallery', v_owner_id)
    RETURNING id INTO v_gallery_id;

    -- 4-A. 삭제 대상 회원 본인 게시글 기반 fixture (게시글 CASCADE 경로 검증용)
    INSERT INTO posts (gallery_id, user_id, title, content, updated_at)
    VALUES (
        v_gallery_id,
        v_member_id,
        'Initial Title',
        'Initial Content',
        CURRENT_TIMESTAMP - INTERVAL '1 hour'
    )
    RETURNING id, updated_at INTO v_post_id, v_old_updated_at;

    -- posts updated_at 자동 갱신 트리거 검증
    UPDATE posts SET title = 'Updated Title' WHERE id = v_post_id;
    SELECT updated_at INTO v_new_updated_at FROM posts WHERE id = v_post_id;

    IF v_new_updated_at <= v_old_updated_at THEN
        RAISE EXCEPTION 'trg_posts_updated_at trigger did not update updated_at (% <= %)', v_new_updated_at, v_old_updated_at;
    END IF;

    -- 첨부파일 선업로드(post_id IS NULL) 및 게시글 연결 첨부파일 검증
    INSERT INTO post_attachments (post_id, original_name, stored_path, file_type, file_size, is_inline_image)
    VALUES (NULL, 'temp_inline.png', 'temp/verify_inline.png', 'PNG', 1024, TRUE)
    RETURNING id INTO v_temp_attachment_id;

    INSERT INTO post_attachments (post_id, original_name, stored_path, file_type, file_size, is_inline_image)
    VALUES (v_post_id, 'linked_file.txt', 'posts/verify_file.txt', 'TXT', 512, FALSE)
    RETURNING id INTO v_linked_attachment_id;

    INSERT INTO comments (post_id, user_id, content, updated_at)
    VALUES (
        v_post_id,
        v_member_id,
        'Test comment',
        CURRENT_TIMESTAMP - INTERVAL '1 hour'
    )
    RETURNING id, updated_at INTO v_comment_id, v_old_comment_updated_at;

    -- comments updated_at 자동 갱신 트리거 검증
    UPDATE comments SET content = 'Updated comment' WHERE id = v_comment_id;
    SELECT updated_at INTO v_new_comment_updated_at FROM comments WHERE id = v_comment_id;

    IF v_new_comment_updated_at <= v_old_comment_updated_at THEN
        RAISE EXCEPTION 'trg_comments_updated_at trigger did not update updated_at (% <= %)', v_new_comment_updated_at, v_old_comment_updated_at;
    END IF;

    INSERT INTO comment_mentions (comment_id, mentioned_user_id)
    VALUES (v_comment_id, v_member_id);

    INSERT INTO post_reactions (post_id, user_id, type)
    VALUES (v_post_id, v_member_id, 'UP');

    INSERT INTO post_scraps (user_id, post_id)
    VALUES (v_member_id, v_post_id);

    INSERT INTO reports (reporter_id, target_type, target_id, reason)
    VALUES (v_member_id, 'POST', v_post_id, 'Test report');

    INSERT INTO notifications (receiver_id, sender_id, type, target_url)
    VALUES (v_member_id, NULL, 'NEW_COMMENT', '/posts/' || v_post_id);

    -- 4-B. 생존 회원 게시글/댓글 기반 fixture (회원 FK ON DELETE CASCADE 독립 검증용)
    INSERT INTO posts (gallery_id, user_id, title, content)
    VALUES (v_gallery_id, v_survivor_id, 'Survivor Post', 'Post owned by surviving user')
    RETURNING id INTO v_survivor_post_id;

    INSERT INTO comments (post_id, user_id, content)
    VALUES (v_survivor_post_id, v_survivor_id, 'Survivor comment mentioning member')
    RETURNING id INTO v_survivor_comment_id;

    INSERT INTO comments (post_id, user_id, content)
    VALUES (v_survivor_post_id, v_member_id, 'Member comment on survivor post');

    INSERT INTO post_reactions (post_id, user_id, type)
    VALUES (v_survivor_post_id, v_member_id, 'UP');

    INSERT INTO post_scraps (user_id, post_id)
    VALUES (v_member_id, v_survivor_post_id);

    INSERT INTO comment_mentions (comment_id, mentioned_user_id)
    VALUES (v_survivor_comment_id, v_member_id);

    INSERT INTO notifications (receiver_id, sender_id, type, target_url)
    VALUES (v_survivor_id, v_member_id, 'NEW_COMMENT', '/posts/' || v_survivor_post_id)
    RETURNING id INTO v_sent_notification_id;

    -- 4-1. 방장 탈퇴 시 갤러리 유지 (ON DELETE SET NULL) 검증
    DELETE FROM users WHERE id = v_owner_id;

    SELECT COUNT(*), MAX(owner_id)
    INTO v_gallery_exists, v_gallery_owner_after
    FROM galleries
    WHERE id = v_gallery_id;

    IF v_gallery_exists <> 1 OR v_gallery_owner_after IS NOT NULL THEN
        RAISE EXCEPTION 'ON DELETE SET NULL check failed for galleries.owner_id (exists=%, owner_id=%)', v_gallery_exists, v_gallery_owner_after;
    END IF;

    -- 4-2. 일반 회원 탈퇴 시 연관 데이터 물리 삭제 (ON DELETE CASCADE) 검증
    DELETE FROM users WHERE id = v_member_id;

    -- 생존 회원의 게시글·댓글 및 임시 첨부파일(post_id IS NULL)은 유지되어야 함
    SELECT COUNT(*) INTO v_survivor_post_exists FROM posts WHERE id = v_survivor_post_id;
    SELECT COUNT(*) INTO v_survivor_comment_exists FROM comments WHERE id = v_survivor_comment_id;
    SELECT COUNT(*) INTO v_temp_attachment_exists FROM post_attachments WHERE id = v_temp_attachment_id;
    SELECT COUNT(*) INTO v_linked_attachment_count FROM post_attachments WHERE id = v_linked_attachment_id;

    IF v_survivor_post_exists <> 1
       OR v_survivor_comment_exists <> 1
       OR v_temp_attachment_exists <> 1
       OR v_linked_attachment_count <> 0 THEN
        RAISE EXCEPTION 'Survivor or attachment check failed (survivor_post=%, survivor_comment=%, temp_attachment=%, linked_attachment=%)',
            v_survivor_post_exists, v_survivor_comment_exists, v_temp_attachment_exists, v_linked_attachment_count;
    END IF;

    -- 삭제 대상 회원의 본인 글 하위 + 생존 회원 글/댓글 하위 데이터 모두 0건이어야 함
    SELECT COUNT(*) INTO v_member_posts FROM posts WHERE user_id = v_member_id;
    SELECT COUNT(*) INTO v_member_comments FROM comments WHERE user_id = v_member_id;
    SELECT COUNT(*) INTO v_member_reactions FROM post_reactions WHERE user_id = v_member_id;
    SELECT COUNT(*) INTO v_member_scraps FROM post_scraps WHERE user_id = v_member_id;
    SELECT COUNT(*) INTO v_member_reports FROM reports WHERE reporter_id = v_member_id;
    SELECT COUNT(*) INTO v_member_notifications FROM notifications WHERE receiver_id = v_member_id;
    SELECT COUNT(*) INTO v_member_sent_notis FROM notifications WHERE id = v_sent_notification_id;
    SELECT COUNT(*) INTO v_member_mentions FROM comment_mentions WHERE mentioned_user_id = v_member_id;

    IF v_member_posts <> 0
       OR v_member_comments <> 0
       OR v_member_reactions <> 0
       OR v_member_scraps <> 0
       OR v_member_reports <> 0
       OR v_member_notifications <> 0
       OR v_member_sent_notis <> 0
       OR v_member_mentions <> 0 THEN
        RAISE EXCEPTION 'ON DELETE CASCADE check failed (posts=%, comments=%, reactions=%, scraps=%, reports=%, notifications=%, sent_notifications=%, mentions=%)',
            v_member_posts, v_member_comments, v_member_reactions, v_member_scraps, v_member_reports, v_member_notifications, v_member_sent_notis, v_member_mentions;
    END IF;

    RAISE NOTICE 'ALL DB SCHEMA, TRIGGER, AND FK CONSTRAINT CHECKS PASSED.';
END $$;

ROLLBACK;