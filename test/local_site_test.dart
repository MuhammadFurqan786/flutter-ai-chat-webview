import 'dart:convert';
import 'dart:io';

import 'package:ask_webview/local_site.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalSite site;
  late HttpClient client;

  setUpAll(() async {
    // flutter_test answers every HttpClient request with 400; this test talks to a real local server.
    HttpOverrides.global = null;
    site = await LocalSite.start();
    client = HttpClient();
  });

  tearDownAll(() async {
    client.close(force: true);
    await site.stop();
  });

  Future<(int, String)> get(String path, {String method = 'GET'}) async {
    final request = await client.openUrl(method, site.home.resolve(path));
    final response = await request.close();
    return (response.statusCode, await response.transform(utf8.decoder).join());
  }

  test('the page is served with the SDK address filled in', () async {
    final (status, body) = await get('/');
    expect(status, 200);
    expect(body, contains('<aiconnect-chat'));
    expect(body, contains(LocalSite.sdkUrl));
    expect(body, isNot(contains('__AICONNECT_SDK__')));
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
}
