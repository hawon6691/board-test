# 🚀 Backend Project Template

백엔드 프로젝트(NestJS, Express, Spring Boot, Django)를 빠르게 시작하기 위한 공통 템플릿 레포지토리입니다.

---

## 📌 Git 컨벤션

이슈 생성부터 브랜치, 커밋 메시지까지 라벨을 기준으로 통일하여 관리합니다.

### 1. 라벨 및 템플릿 목록
| 라벨 | 이슈 말머리 | 설명 |
| :--- | :--- | :--- |
| `feature` | `[FEAT]` | 새로운 기능 추가 및 구현 |
| `bug` | `[BUG]` | 의도하지 않은 동작이나 오류 수정 (일반 버그) |
| `hotfix` | `[HOTFIX]` | 운영 환경에서 발생한 치명적 버그의 긴급 수정 |
| `refactor` | `[REFACT]` | 결과의 변경 없이 코드의 구조나 가독성, 성능 개선 |
| `perf` | `[PERF]` | 쿼리 튜닝, 인덱스 추가, 캐싱 도입 등 응답 속도 및 처리량 개선 |
| `db` | `[DB]` | 테이블 설계, 스키마 변경, 마이그레이션 스크립트 작성 |
| `infra` | `[INFRA]` | Docker, GitHub Actions, 클라우드 및 웹 서버 설정 등 배포·인프라 구성 |
| `test` | `[TEST]` | 테스트 코드 작성 및 수정 |
| `docs` | `[DOCS]` | README, 주석, API 문서 수정 등 코드 변경 없는 문서 작업 |
| `chore` | `[CHORE]` | 빌드 설정, 패키지 매니저 수정 등 프로덕션 코드 변경 없는 기타 작업 |

### 2. 브랜치 & 커밋 규칙
* **브랜치명:** `라벨/#이슈번호/구현할내용` (예: `feature/#12/social-login`)
* **커밋 메시지:** `라벨: (#이슈번호) 구현한 내용` (예: `feature: (#12) 카카오 로그인 API 구현`)
* **PR 작성:** 본문에 `Closes #이슈번호`를 기입하여 머지 시 이슈가 자동으로 닫히도록 합니다.

---

## 📚 프레임워크별 Swagger (OpenAPI 3.0) 초기 설정

새 프로젝트 생성 후 아래 가이드를 참고하여 API 문서화를 바로 연동할 수 있습니다.

### 1. NestJS (TypeScript)
**설치**
```bash
npm install --save @nestjs/swagger
```

**`main.ts` 설정**
```typescript
import { NestFactory } from '@nestjs/core';
import { SwaggerModule, DocumentBuilder } from '@nestjs/swagger';
import { AppModule } from './app.module';

async function bootstrap() {
  const app = await NestFactory.create(AppModule);

  const config = new DocumentBuilder()
    .setTitle('API 명세서')
    .setDescription('API 설명')
    .setVersion('1.0')
    .addBearerAuth()
    .build();
  const document = SwaggerModule.createDocument(app, config);
  SwaggerModule.setup('api-docs', app, document); // 접속: /api-docs

  await app.listen(3000);
}
bootstrap();
```

---

### 2. Express.js (JavaScript)
**설치**
```bash
npm install swagger-ui-express swagger-jsdoc
```

**`app.js` 설정**
```javascript
const express = require('express');
const swaggerUi = require('swagger-ui-express');
const swaggerJsdoc = require('swagger-jsdoc');

const app = express();

const options = {
  definition: {
    openapi: '3.0.0',
    info: {
      title: 'API 명세서',
      version: '1.0.0',
    },
  },
  apis: ['./routes/*.js'],
};

const specs = swaggerJsdoc(options);
app.use('/api-docs', swaggerUi.serve, swaggerUi.setup(specs)); // 접속: /api-docs
```

---

### 3. Spring Boot (Java)
Spring Boot 3.x 이상 기준이며, 의존성 추가 후 별도 설정 없이 `/swagger-ui/index.html`로 접속 가능합니다.

**`build.gradle` 의존성 추가**
```groovy
dependencies {
    implementation 'org.springdoc:springdoc-openapi-starter-webmvc-ui:2.8.5'
}
```

---

### 4. Django (Python)
DRF(Django REST Framework) 환경 기준입니다.

**설치**
```bash
pip install drf-spectacular
```

**`settings.py` 설정**
```python
INSTALLED_APPS = [
    # ...
    'rest_framework',
    'drf_spectacular',
]

REST_FRAMEWORK = {
    'DEFAULT_SCHEMA_CLASS': 'drf_spectacular.openapi.AutoSchema',
}
```

**`urls.py` 라우팅 추가**
```python
from django.urls import path
from drf_spectacular.views import SpectacularAPIView, SpectacularSwaggerView

urlpatterns = [
    path('api/schema/', SpectacularAPIView.as_view(), name='schema'),
    path('api/docs/', SpectacularSwaggerView.as_view(url_name='schema'), name='swagger-ui'),
]
```