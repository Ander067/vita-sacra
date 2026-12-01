# vita_sacra_app

Vita Sacra mobile application.

## API configuration

Set `API_BASE_URL` with `--dart-define` to configure the FastAPI server URL.
The Web PHP page reads `VITA_SACRA_API_URL` from `backend/.env` when resolving
profile-photo requests. Set it to the public FastAPI base URL; it defaults to
`http://127.0.0.1:8000` for local development.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
