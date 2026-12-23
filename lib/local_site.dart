// Serves the chat page from the app's own assets on a loopback address, and the notes' MCP tools beside it.
//
// Why not loadFlutterAsset: a file:// page has an opaque origin, so it has no secure context
// (crypto.subtle, which the PKCE sign in needs, is missing) and no stable origin for the sign in
// to come back to. http://127.0.0.1 is a secure context in Chromium, and a fixed port keeps the
// same origin, and so the same sessionStorage, across the round trip to the sign in page.
//
// Any app on the phone can reach 127.0.0.1, so the tools answer only a request that carries this launch's
// key in a cookie, which the app sets in its own WebView alone, and that comes from the page's origin.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'mcp/notes_mcp.dart';

class LocalSite {
  LocalSite._(this._server, this._mcp, this.key);

  static const int port = 8787;
  static const String keyCookie = 'notes_key';
  static const String mcpPath = '/api/mcp';
  static const String _assetRoot = 'assets/web';
  static const int _maxBody = 1 << 20;

  // The chat script. A build can point it at a local copy of the SDK, for example a build of a
  // pull request, with --dart-define=AICONNECT_SDK=/sdk/aiconnect-elements.js
  static const String sdkUrl = String.fromEnvironment(
    'AICONNECT_SDK',
    defaultValue:
        'https://cdn.jsdelivr.net/npm/@tensorpass/aiconnect-elements@0.1.26/dist/aiconnect-elements.js',
  );

  // The site's public TensorPass key (tpk_...), which turns on 3 free answers a day and Sign in with TensorPass.
  // It is public by design, but each developer should use their own: --dart-define=AICONNECT_SITE_KEY=tpk_...
  static const String siteKey = String.fromEnvironment('AICONNECT_SITE_KEY');

  final HttpServer _server;
  final NotesMcp? _mcp;

  // A new random key on every launch, for the tools' cookie.
  final String key;

  static String get origin => 'http://127.0.0.1:$port';
  Uri get home => Uri.parse('$origin/');

  static Future<LocalSite> start({NotesMcp? mcp}) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    final random = Random.secure();
    final key = base64UrlEncode(
      List<int>.generate(24, (_) => random.nextInt(256)),
    );
    final site = LocalSite._(server, mcp, key);
    server.listen(site._handle);
    return site;
  }

  Future<void> stop() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    try {
      if (request.uri.path == mcpPath) {
        await _handleMcp(request);
      } else {
        await _handleAsset(request);
      }
    } catch (_) {
      response.statusCode = HttpStatus.internalServerError;
    }
    await response.close();
  }

  // Only GET of a known asset. Query strings (the sign in returns with ?code=...&state=...) are ignored
  // here and read by the page's own script.
  Future<void> _handleAsset(HttpRequest request) async {
    final response = request.response;
    final path = request.uri.path == '/' ? '/index.html' : request.uri.path;
    if (request.method != 'GET' || path.contains('..')) {
      response.statusCode = HttpStatus.methodNotAllowed;
      return;
    }
    try {
      final data = await rootBundle.load('$_assetRoot$path');
      var bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      if (path == '/index.html') {
        final html = utf8
            .decode(bytes)
            .replaceAll('__AICONNECT_SDK__', sdkUrl)
            .replaceAll('__AICONNECT_SITE_KEY__', _attribute(siteKey));
        bytes = utf8.encode(html);
      }
      response.headers.contentType = _typeOf(path);
      response.add(bytes);
    } on FlutterError {
      response.statusCode = HttpStatus.notFound;
    }
  }

  Future<void> _handleMcp(HttpRequest request) async {
    final response = request.response;
    final mcp = _mcp;
    if (mcp == null) {
      response.statusCode = HttpStatus.notFound;
      return;
    }
    if (!_trusted(request)) {
      response.statusCode = HttpStatus.forbidden;
      return;
    }
    // No event stream and no session to end: the transport lets a server answer 405 to GET and DELETE.
    if (request.method != 'POST') {
      response.statusCode = HttpStatus.methodNotAllowed;
      response.headers.set(HttpHeaders.allowHeader, 'POST');
      return;
    }
    if (request.contentLength > _maxBody) {
      response.statusCode = HttpStatus.requestEntityTooLarge;
      return;
    }
    final Object? message;
    try {
      message = jsonDecode(await utf8.decodeStream(request));
    } on FormatException {
      response.statusCode = HttpStatus.badRequest;
      return;
    }
    final answer = await mcp.handle(message);
    if (answer == null) {
      response.statusCode = HttpStatus.accepted;
      return;
    }
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(answer));
  }

  // The launch's key in the cookie, and the page's own origin when the browser names one.
  bool _trusted(HttpRequest request) {
    final cookie = request.cookies
        .where((c) => c.name == keyCookie)
        .map((c) => c.value)
        .firstOrNull;
    final from = request.headers.value('origin');
    return cookie != null &&
        _sameText(cookie, key) &&
        (from == null || from == origin);
  }

  // Compares in time that does not depend on where the texts differ.
  static bool _sameText(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  // Only the characters a tpk_ key holds, so a key never breaks out of its HTML attribute.
  static String _attribute(String value) =>
      value.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');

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
