---
name: "✨ Feature Request"
about: 새로운 기능 제안
title: "[FEAT] 회원가입, 로그인 및 로그아웃 인증(Auth) API 구현"
labels: feature
assignees: ""
---

## ✨ 기능 요약

> 어떤 기능인지 한 줄로 설명해주세요.

JWT 기반 회원 인증 및 비밀번호 암호화 처리 구현

## 📋 요구사항

> 구현해야 할 세부 사항을 체크리스트로 작성해주세요.

- [ ] POST /api/auth/signup: 이메일·닉네임 중복 검증, 비밀번호 해싱(bcrypt/argon2) 후 회원 생성
- [ ] POST /api/auth/login: 자격 검증 후 Access Token 및 Refresh Token 발급
- [ ] POST /api/auth/logout: 토큰 무효화(블랙리스트 또는 Refresh Token 삭제) 처리
