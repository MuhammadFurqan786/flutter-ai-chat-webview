// A Flutter app with an AI chat screen: the chat is an AI Connect <aiconnect-chat> page shown in
// webview_flutter, answered by the visitor's own AI account rather than the app's API key.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import 'local_site.dart';
import 'route.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final site = await LocalSite.start();
  // Debug builds let Chrome DevTools attach to the WebView (chrome://inspect).
  if (kDebugMode && defaultTargetPlatform == TargetPlatform.android) {
    await AndroidWebViewController.enableDebugging(true);
  }
  runApp(AskApp(site: site));
}

class AskApp extends StatelessWidget {
  const AskApp({super.key, required this.site});

  final LocalSite site;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ask',
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF3B5BDB),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: const Color(0xFF3B5BDB),
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: HomeScreen(site: site),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.site});

  final LocalSite site;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final WebViewController _chat = _chatController(widget.site.home);

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) => _onBack(didPop),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Ask AI'),
          actions: [
            IconButton(
              tooltip: 'Start again',
              icon: const Icon(Icons.refresh),
              onPressed: () => _chat.loadRequest(widget.site.home),
            ),
          ],
        ),
        body: SafeArea(child: WebViewWidget(controller: _chat)),
      ),
    );
  }

  // Android back walks back through the chat's own pages first (a sign in leaves some), then leaves.
  Future<void> _onBack(bool didPop) async {
    if (didPop) return;
    if (await _chat.canGoBack()) {
      await _chat.goBack();
      return;
    }
    await SystemNavigator.pop();
  }
}

WebViewController _chatController(Uri home) {
  final controller = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setNavigationDelegate(NavigationDelegate(onNavigationRequest: _route))
    ..loadRequest(home);
  return controller;
}

// The page, its sign in pages and their returns stay in the WebView, since the sign in must come back
// to the same page. Schemes a WebView cannot open (intent:, mailto:, tel:, market:) go to the system.
Future<NavigationDecision> _route(NavigationRequest request) async {
  final uri = Uri.tryParse(request.url);
  switch (routeOf(uri)) {
    case LinkTarget.webView:
      return NavigationDecision.navigate;
    case LinkTarget.system:
      await launchUrl(uri!, mode: LaunchMode.externalApplication);
      return NavigationDecision.prevent;
    case LinkTarget.drop:
      return NavigationDecision.prevent;
  }
}
