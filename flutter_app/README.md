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
