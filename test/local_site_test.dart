import 'dart:convert';
import 'dart:io';

import 'package:ask_webview/local_site.dart';
import 'package:ask_webview/mcp/notes_mcp.dart';
import 'package:ask_webview/notes/notes_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalSite site;
  late HttpClient client;

  setUpAll(() async {
    // flutter_test answers every HttpClient request with 400; this test talks to a real local server.
    HttpOverrides.global = null;
    site = await LocalSite.start(mcp: NotesMcp(NotesStore.inMemory()));
    client = HttpClient();
  });

  tearDownAll(() async {
    client.close(force: true);
    await site.stop();
  });

  Future<(int, String)> get(
    String path, {
    String method = 'GET',
    String? cookie,
    String? origin,
    String? body,
  }) async {
    final request = await client.openUrl(method, site.home.resolve(path));
    if (cookie != null) {
      request.headers.set(
        HttpHeaders.cookieHeader,
        '${LocalSite.keyCookie}=$cookie',
      );
    }
    if (origin != null) request.headers.set('origin', origin);
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(body);
    }
    final response = await request.close();
    return (response.statusCode, await response.transform(utf8.decoder).join());
  }

  test('the page is served with the SDK address filled in', () async {
    final (status, body) = await get('/');
    expect(status, 200);
    expect(body, contains('<aiconnect-chat'));
    expect(body, contains(LocalSite.sdkUrl));
    expect(body, isNot(contains('__AICONNECT_SDK__')));
    // No key in a default build: the attribute is empty, which the SDK reads as no key.
    expect(body, contains('data-site-key=""'));
  });

  test('the sign in return, with its query, gets the same page', () async {
    final (status, body) = await get('/?code=abc&state=xyz');
    expect(status, 200);
    expect(body, contains('<aiconnect-chat'));
  });

  test('an unknown path is 404 and anything but GET is refused', () async {
    expect((await get('/nope.js')).$1, 404);
    expect((await get('/', method: 'POST')).$1, 405);
  });

  const ping = '{"jsonrpc":"2.0","id":1,"method":"ping"}';

  test(
    'the tools answer only with the launch key and from the page origin',
    () async {
      expect(
        (await get(LocalSite.mcpPath, method: 'POST', body: ping)).$1,
        403,
      );
      expect(
        (await get(
          LocalSite.mcpPath,
          method: 'POST',
          cookie: 'wrong',
          body: ping,
        )).$1,
        403,
      );
      final other = await get(
        LocalSite.mcpPath,
        method: 'POST',
        cookie: site.key,
        origin: 'https://evil.example',
        body: ping,
      );
      expect(other.$1, 403);
      final (status, answer) = await get(
        LocalSite.mcpPath,
        method: 'POST',
        cookie: site.key,
        origin: LocalSite.origin,
        body: ping,
      );
      expect(status, 200);
      expect(answer, contains('"result":{}'));
    },
  );

  test(
    'the tools refuse GET, which would open an event stream, and broken JSON',
    () async {
      expect((await get(LocalSite.mcpPath, cookie: site.key)).$1, 405);
      expect(
        (await get(
          LocalSite.mcpPath,
          method: 'POST',
          cookie: site.key,
          body: '{oops',
        )).$1,
        400,
      );
    },
  );

  test('two launches never share a key', () async {
    await site.stop();
    final next = await LocalSite.start(mcp: NotesMcp(NotesStore.inMemory()));
    final firstKey = site.key;
    site = next;
    expect(next.key, isNot(firstKey));
    expect(next.key.length, greaterThanOrEqualTo(32));
  });
}
