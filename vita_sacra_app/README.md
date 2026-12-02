# vita_sacra_app

Vita Sacra mobile application.

## API configuration

Set `API_BASE_URL` with `--dart-define` to configure the FastAPI server URL.
For development, `iniciar_flutter.ps1` uses the private HTTPS MagicDNS URL from
Tailscale Serve when connected and the Vita Sacra route is active; otherwise it
keeps the existing ADB Reverse fallback. An explicit `-ApiBaseUrl` overrides
automatic detection. See
[`backend/README.md`](../backend/README.md#acceder-desde-otra-red-con-tailscale)
for setup and Flutter Run commands. Source changes are picked up by Flutter
Run; an already-installed Release app retains the API URL and code from the
build it was created with.
The Web PHP page reads `VITA_SACRA_API_URL` from `backend/.env` when resolving
profile-photo requests. It must point to a FastAPI URL reachable from the PHP
runtime; the default is `http://127.0.0.1:8000` for local development. A
Tailscale-only URL is reachable only if that runtime is also on the same
tailnet; do not expose the API publicly for this workflow.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
