# Shikela Shop Manager

## API configuration

Debug builds use `http://localhost:8000` when `API_BASE_URL` is not supplied.
On an Android emulator, point the app at the host machine with:

```sh
flutter run --dart-define=APP_ENV=development --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

Production builds require an explicit HTTPS API URL. Set the real API domain
when it is available; the app intentionally has no production-domain fallback:

```sh
flutter build appbundle --release --dart-define=APP_ENV=production --dart-define=API_BASE_URL=https://<real-api-domain>
```

HTTP URLs are accepted only for non-release development builds. Android
cleartext traffic is enabled only by the debug manifest; the main manifest has
no cleartext allowance for release builds.

Earnings mock data is disabled by default. To enable it in a development build,
pass `--dart-define=USE_MOCK_EARNINGS=true`; release builds always use the API.

## Error handling

Repositories convert network, timeout, HTTP, and parsing failures through
`lib/core/errors/error_mapper.dart` into `AppException` values. UI code should
show `userMessage`, use `recovery` to choose its next action, and never display
raw exception text or response bodies. Preserve form state until success, keep
previous loaded data during refresh failures, and use field errors for
validation. Authentication failures map to login/re-login recovery, while
connectivity and timeout failures map to connection/retry actions.
