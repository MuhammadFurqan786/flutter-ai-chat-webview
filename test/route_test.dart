import 'package:ask_webview/route.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'web pages, including the sign in and its return, stay in the WebView',
    () {
      expect(
        routeOf(Uri.parse('http://127.0.0.1:8787/?code=abc&state=xyz')),
        LinkTarget.webView,
      );
      expect(
        routeOf(Uri.parse('https://openrouter.ai/auth?callback_url=x')),
        LinkTarget.webView,
      );
      expect(routeOf(Uri.parse('about:blank')), LinkTarget.webView);
    },
  );

  test('app links go to the system', () {
    expect(
      routeOf(
        Uri.parse('intent://tensorpass.app/open#Intent;scheme=https;end'),
      ),
      LinkTarget.system,
    );
    expect(routeOf(Uri.parse('mailto:hello@example.com')), LinkTarget.system);
    expect(routeOf(Uri.parse('market://details?id=x')), LinkTarget.system);
  });

  test('script and local files are dropped', () {
    expect(routeOf(Uri.parse('javascript:alert(1)')), LinkTarget.drop);
    expect(routeOf(Uri.parse('file:///sdcard/x.html')), LinkTarget.drop);
    expect(routeOf(null), LinkTarget.drop);
  });
}
