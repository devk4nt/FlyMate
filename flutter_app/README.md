# FlyMate (Flutter)

iOS·Android 공용 앱. 네이티브 iOS 앱(`Packages/`, `FlyMate/`)을 대체한다.
백엔드(Supabase)는 그대로 쓰며, 번들 ID도 같아 기존 iOS 앱의 업데이트로 배포된다.

## 구조

```
lib/
├── core/           상수, AppError, LoadingState, 영상 캐시
├── domain/         엔티티, Repository 인터페이스
├── data/           Supabase 구현, 매퍼, 스토리지·실시간 서비스
└── presentation/
    ├── app/            시작 흐름(AppBloc), 탭, 딥링크
    ├── design_system/  FM 컴포넌트와 토큰
    ├── services/       로그인 SDK, 푸시, 분석, 카메라
    └── features/       <기능>/<이름>_bloc.dart + <이름>_view.dart
```

의존성은 안쪽(core)을 향한다. 구현체는 `main.dart`에서만 조립한다.

| Swift(TCA) | Flutter |
|---|---|
| Reducer / State / Action | Bloc / State / Event |
| `@Dependency` Client | `RepositoryProvider` + 생성자 주입 |
| `AsyncStream` + `.cancellable` | `emit.forEach` / `emit.onEach` |
| `TestStore` | `bloc.stream` + mocktail |

## 디자인

크루당(CrewDang)과 같은 무채색 디자인을 쓴다. 뷰에서는 색을 직접 적지 않고 `context.colors`의 역할 토큰을 쓴다.

- **색**: 검정(`ink`)·회색 면(`surface`)·흰 바탕. 색은 상태(완료·대기·삭제)와 미소 리포트 같은 콘텐츠에만 남긴다. 다크 모드는 같은 역할을 뒤집은 짝이다.
- **면**: 카드는 그림자·테두리 없이 회색 면 하나, 모서리 14. 회색 면 안의 칩·배너는 흰 면. 입력칸이 회색이므로 폼 묶음(`FMFormCard`)에는 면을 깔지 않는다.
- **버튼·칩**: 알약 모양. 고른 쪽만 검정으로 채운다.
- **플레이어**: 내 영상에서는 받은 피드백이 남긴 시점에 맞춰 카드로 뜬다(`FeedbackCues`). 재생 막대의 큰 흰 점은 미확인, 작은 회색 점은 확인한 피드백이다.
- **제목**: 탭 첫 화면은 왼쪽 정렬 큰 제목(`FMRootAppBar`), 하위 화면은 가운데 작은 제목.

## 실행

```bash
cp config/example.json config/staging.json   # 값 채우기 (커밋되지 않음)
flutter run --dart-define-from-file=config/staging.json
```

iOS는 카카오 URL 스킴 때문에 한 번 더 필요하다.

```bash
scripts/ios_config.sh config/staging.json
```

| 파일 | 용도 | 없으면 |
|---|---|---|
| `config/<환경>.json` | Supabase, 카카오, Apple 웹 로그인 | 안내 화면만 표시 |
| `android/app/google-services.json` | Android 푸시·분석 | 해당 기능 없이 동작 |
| `ios/Runner/GoogleService-Info.plist` | iOS 푸시·분석 | 해당 기능 없이 동작 |
| `android/key.properties` | Play 업로드 서명 | 디버그 키로 서명 |

## 검증

```bash
dart analyze . && flutter test
```

## 기존 데이터와 맞춰야 하는 것

- 스토리지 경로는 **대문자 UUID** (`StoragePaths`). Swift 앱의 규칙이며 스토리지 키는 대소문자를 구분한다.
- iOS 1.x의 로그인 세션은 키체인에서 읽어 이어간다 (`legacy_session.dart`, `AppDelegate.swift`).
- 초대 링크의 `?code=`를 OAuth 콜백으로 오인하지 않도록 `detectSessionInUri`를 끈다.
- iOS 1.x가 예약한 미소 알림(`smile-reminder-0~6`)은 플러그인으로 지울 수 없어 `AppDelegate.swift`에서 지운다.
