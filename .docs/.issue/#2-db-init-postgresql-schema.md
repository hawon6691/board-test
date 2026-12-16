---
name: "🗄️ DB Request"
about: 테이블 설계, 스키마 변경 및 마이그레이션 작업
title: "[DB] PostgreSQL 확장 모듈 설정 및 핵심 스키마(DDL) 구축"
labels: db
assignees: ""
---

## 🗄️ DB 작업 요약

> 어떤 데이터베이스 설계 또는 변경 작업인지 한 줄로 설명해주세요.

전체 15개 테이블 생성, 외래키 제약조건(CASCADE/SET NULL) 및 트리거/확장 모듈 적용

## 📋 요구사항

> 수행해야 할 세부 사항을 체크리스트로 작성해주세요.

- [ ] 부분 일치 검색 성능 최적화를 위한 pg_trgm 확장 모듈 활성화
- [ ] updated_at 컬럼 자동 갱신용 공통 트리거 함수(update_modified_column) 생성
- [ ] 회원/갤러리 영역 테이블 생성 (users, galleries, gallery_managers, gallery_categories, gallery_tags, gallery_bans)
- [ ] 게시글 영역 테이블 생성 (posts, post_attachments, post_tags, post_reactions, post_scraps)
- [ ] 댓글/신고/알림 영역 테이블 생성 (comments, comment_mentions, reports, notifications)
- [ ] 회원 탈퇴 시 물리 삭제(ON DELETE CASCADE) 및 방장 탈퇴 시 갤러리 유지(ON DELETE SET NULL) 제약조건 검증