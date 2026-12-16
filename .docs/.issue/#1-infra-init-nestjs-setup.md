---
name: "🚀 Infra Request"
about: CI/CD, Docker, 서버 및 배포 환경 구성
title: "[INFRA] NestJS 프로젝트 초기 세팅 및 공통 인프라 구성"
labels: infra
assignees: ""
---

## 🚀 인프라 작업 요약

> 어떤 인프라 또는 배포 파이프라인 작업인지 한 줄로 설명해주세요.

TypeScript 기반 NestJS 프로젝트 생성, 환경 변수 관리 및 Swagger 문서화 환경 구축

## 📋 요구사항

> 수행해야 할 세부 사항을 체크리스트로 작성해주세요.

- [ ] NestJS 프로젝트 초기화 및 디렉토리 구조 설계 (도메인별 모듈 분리)
- [ ] @nestjs/config를 활용한 환경 변수(.env) 설정 및 유효성 검증
- [ ] Supabase PostgreSQL 연동 설정 (TypeORM 또는 Prisma 세팅)
- [ ] Swagger(@nestjs/swagger) 기본 설정 및 API 문서 경로 구성
- [ ] 전역 예외 필터(Exception Filter), 응답 인터셉터, ValidationPipe 설정