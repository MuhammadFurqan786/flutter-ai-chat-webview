// Serves the chat page from the app's own assets on a loopback address.
//
// Why not loadFlutterAsset: a file:// page has an opaque origin, so it has no secure context
// (crypto.subtle, which the PKCE sign in needs, is missing) and no stable origin for the sign in
// to come back to. http://127.0.0.1 is a secure context in Chromium, and a fixed port keeps the
// same origin, and so the same sessionStorage, across the round trip to the sign in page.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class LocalSite {
  LocalSite._(this._server);

  static const int port = 8787;
  static const String _assetRoot = 'assets/web';

  // The chat script. A build can point it at a local copy of the SDK, for example a build of a
  // pull request, with --dart-define=AICONNECT_SDK=/sdk/aiconnect-elements.js
  static const String sdkUrl = String.fromEnvironment(
    'AICONNECT_SDK',
    defaultValue:
        'https://cdn.jsdelivr.net/npm/@tensorpass/aiconnect-elements@0.1.26/dist/aiconnect-elements.js',
  );

  final HttpServer _server;

  Uri get home => Uri.parse('http://127.0.0.1:$port/');

  static Future<LocalSite> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    final site = LocalSite._(server);
    server.listen(site._handle);
    return site;
  }

  Future<void> stop() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    // Only GET of a known asset. Query strings (the sign in returns with ?code=...&state=...) are
    // ignored here and read by the page's own script.
    final path = request.uri.path == '/' ? '/index.html' : request.uri.path;
    if (request.method != 'GET' || path.contains('..')) {
      response.statusCode = HttpStatus.methodNotAllowed;
      await response.close();
      return;
    }
    try {
      final data = await rootBundle.load('$_assetRoot$path');
      var bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      if (path == '/index.html') {
        final html = utf8.decode(bytes).replaceAll('__AICONNECT_SDK__', sdkUrl);
        bytes = utf8.encode(html);
      }
      response.headers.contentType = _typeOf(path);
      response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      response.add(bytes);
    } on FlutterError {
      response.statusCode = HttpStatus.notFound;
    }
    await response.close();
  }

  static ContentType _typeOf(String path) {
    if (path.endsWith('.html')) return ContentType.html;
    if (path.endsWith('.js')) {
      return ContentType('text', 'javascript', charset: 'utf-8');
    }
    if (path.endsWith('.css')) {
      return ContentType('text', 'css', charset: 'utf-8');
    }
    if (path.endsWith('.json')) return ContentType.json;
    return ContentType.binary;
  }
}
