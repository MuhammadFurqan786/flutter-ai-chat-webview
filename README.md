# Flutter AI chat in a WebView

A small Flutter app whose chat screen is an [AI Connect](https://github.com/tensorpass/aiconnect) `<aiconnect-chat>` page inside `webview_flutter`. The chat answers with the visitor's own AI account (AI Wallet, or a web sign in such as OpenRouter), so the app ships no API key and pays for no tokens.

<img src="docs/chat.png" width="280" alt="The chat screen on Android, with Install AI Wallet and Sign in with OpenRouter">

## What it shows

- **A secure, stable origin for the page.** The app serves its page from its own assets on `http://127.0.0.1:8787` with a small `HttpServer` (`lib/local_site.dart`). A `file://` page from `loadFlutterAsset` has an opaque origin: no `crypto.subtle`, which the PKCE sign in needs, and no fixed address for the sign in to come back to. Loopback is a secure context, and the fixed port keeps the same origin, and so the same `sessionStorage`, across the round trip to the sign in page.
- **Cleartext for loopback only.** `network_security_config.xml` allows plain HTTP to `127.0.0.1` and nothing else.
- **Sign in stays in the WebView.** Web pages, including the sign in and its return, stay in the WebView. `intent:`, `mailto:`, `market:` and similar links go to the system, and `javascript:` and `file:` links are dropped (`lib/route.dart`).
- **Back button.** Android back walks back through the chat's own pages before it leaves the app.
- **Debugging.** Debug builds turn on WebView debugging, so `chrome://inspect` attaches to the chat page.

## Run it

```bash
flutter pub get
flutter run
```

Flutter 3.44, `webview_flutter` 4.14. Tested on an Android 16 emulator with Android System WebView 159. The iOS project is the Flutter default and is not tested yet.

## Known issue: web sign in in `webview_flutter` on Android

`webview_flutter_android` turns multiple windows on for every WebView. In AI Connect 0.1.26 that sends the web sign in down the popup path, the sign in replaces the page, and the visitor comes back with `?code=` in the address and no account. Reported in [tensorpass/aiconnect#1134](https://github.com/tensorpass/aiconnect/issues/1134), fix in [tensorpass/aiconnect#1135](https://github.com/tensorpass/aiconnect/pull/1135).

This app was used to check that fix on a real WebView. To run it against a local build of the SDK:

```bash
# in a clone of tensorpass/aiconnect, on the branch to test
npm ci && npm run build
cp packages/elements/dist/aiconnect-elements.js <this repo>/assets/web/sdk/

# here
flutter run --dart-define=AICONNECT_SDK=/sdk/aiconnect-elements.js
```

| main 9d8e164: the return is dropped | PR #1135: the page finishes the sign in |
| --- | --- |
| <img src="docs/review-main.png" width="260" alt="Back on the page, Sign in with OpenRouter offered again, no message"> | <img src="docs/review-pr.png" width="260" alt="Back on the page, the code is exchanged, and a made up code gets OpenRouter did not finish the sign in"> |

Both runs return a made-up `code` with the sign in's real `state`, so the PR side ends in the expected refusal of that code. What matters is that it tries.

## Tests

```bash
flutter test
```

`test/route_test.dart` covers where each link goes. `test/local_site_test.dart` starts the loopback server and checks the page, the sign in return with its query, and the refusals.

## License

MIT. AI Connect is Apache 2.0, by TensorPass. This project is not affiliated with TensorPass.
