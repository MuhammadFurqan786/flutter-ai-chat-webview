# Notes with an AI chat, in Flutter

A small Flutter notes app with an **Ask AI** tab that can read your notes. The chat is an [AI Connect](https://github.com/tensorpass/aiconnect) `<aiconnect-chat>` page inside `webview_flutter`, and it answers with the user's own AI account (AI Wallet, or a web sign in such as OpenRouter). The app ships no API key and pays for no tokens. The notes reach the chat as MCP tools that the app serves itself, so they never leave the phone except as the tool results the user's own AI reads.

<img src="docs/notes.png" width="260" alt="The Notes tab with four notes"> <img src="docs/chat.png" width="260" alt="The Ask AI tab, Ask your notes, with Install AI Wallet and Sign in with OpenRouter">

## How to use it

1. **Notes tab.** Write notes with +, tap one to edit it, swipe it left to delete it (with Undo). They are saved on the phone. The first launch adds three sample notes.
2. **Ask AI tab.** Connect an AI account once: install AI Wallet, or tap **Sign in with OpenRouter**. Then ask things like "What did I write about Compose?" or "Summarise my release checklist". The chat searches and reads your notes before it answers.
3. **Adding notes from the chat.** Ask "Save a note about Hilt scopes". The chat shows an approval card first, and the note appears in the Notes tab once you allow it.

## How it works

- **The notes as MCP tools** (`lib/mcp/notes_mcp.dart`): `list_notes`, `search_notes`, `get_note` and `add_note`, served at `/api/mcp` over MCP's Streamable HTTP transport, in plain JSON with no session. The three read tools carry `readOnlyHint`, so they run without asking. `add_note` does not, so with `approval="ask"` the chat asks before every write.
- **A secure, stable origin for the page** (`lib/local_site.dart`): the page is served from the app's assets on `http://127.0.0.1:8787` by a small `HttpServer`. A `file://` page from `loadFlutterAsset` has an opaque origin: no `crypto.subtle`, which the PKCE sign in needs, and no fixed address for the sign in to come back to. Loopback is a secure context, and the fixed port keeps the same origin, and so the same `sessionStorage`, across the round trip to the sign in page.
- **Only this app's WebView can reach the notes.** Any app on the phone can open a connection to 127.0.0.1, so `/api/mcp` answers only a request that carries a random key made at each launch. The app puts the key in a cookie in its own WebView and nowhere else, and the server also checks that the request comes from the page's own origin. Without the key the answer is 403.
- **Cleartext for loopback only.** `network_security_config.xml` allows plain HTTP to `127.0.0.1` and nothing else.
- **Links.** Web pages, including the sign in and its return, stay in the WebView. `intent:`, `mailto:`, `market:` and similar links go to the system, and `javascript:` and `file:` links are dropped (`lib/route.dart`).
- **Back button.** Android back walks back through the chat's own pages, then to Notes, then out.
- **Debugging.** Debug builds turn on WebView debugging, so `chrome://inspect` attaches to the chat page.

## Run it

```bash
flutter pub get
flutter run
```

To answer without an AI account of your own, give the build your TensorPass site key. It turns on 3 free answers a day and Sign in with TensorPass, and works on `http://127.0.0.1`. Get one at https://plan.tensorpass.app/sites (it starts with `tpk_` and is public, but use your own):

```bash
flutter run --dart-define=AICONNECT_SITE_KEY=tpk_...
```

Without a key, the chat needs AI Wallet or an OpenRouter account with credits. AI Connect's Web Components always ask OpenRouter for `openrouter/auto`, so OpenRouter's free models are not reachable from them.

Flutter 3.44, `webview_flutter` 4.14. Tested on an Android 16 emulator with Android System WebView 159: the notes screens by hand, and the tools with AI Connect's own MCP client (`McpToolSource`) against the app's server. The iOS project is the Flutter default and is not tested yet.

## Web sign in and webview_flutter's multiple windows

`webview_flutter_android` turns multiple windows on for every WebView. With AI Connect 0.1.26 that sends the web sign in down the popup path: the sign in replaces the page, and the user comes back with `?code=` in the address and no account ([tensorpass/aiconnect#1134](https://github.com/tensorpass/aiconnect/issues/1134)).

The app turns multiple windows off for its chat WebView before the page loads (`SingleWindowPlugin.kt`, through the plugin's `WebViewFlutterAndroidExternalApi`). `window.open` then answers the page's own window, and AI Connect signs in through the page and finishes on its return, which works with the released SDK. Links with `target="_blank"` open in the same WebView, where the back button brings the chat back.

The SDK side of the fix is [tensorpass/aiconnect#1135](https://github.com/tensorpass/aiconnect/pull/1135). This app was used to check it on a real WebView, at commit 07ffd05, before the app turned multiple windows off. To repeat that check, check out 07ffd05 and run it against a local build of the SDK:

```bash
# in a clone of tensorpass/aiconnect, on the branch to test
npm ci && npm run build
cp packages/elements/dist/aiconnect-elements.js <this repo>/assets/web/sdk/

# here, at 07ffd05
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

`test/notes_mcp_test.dart` covers the handshake, the tool list and its hints, and each tool. `test/local_site_test.dart` starts the loopback server and checks the page, the sign in return, the key and origin checks on the tools, and the refusals. `test/route_test.dart` covers where each link goes.

## License

MIT. AI Connect is Apache 2.0, by TensorPass. This project is not affiliated with TensorPass.
