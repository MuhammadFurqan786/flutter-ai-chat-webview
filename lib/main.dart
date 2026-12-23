// A notes app whose AI chat can read the notes: the chat is an AI Connect <aiconnect-chat> page in
// webview_flutter, answered by the user's own AI account rather than the app's API key, and the notes reach it
// as MCP tools served by the app itself (lib/mcp/notes_mcp.dart).
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import 'local_site.dart';
import 'mcp/notes_mcp.dart';
import 'notes/notes_screen.dart';
import 'notes/notes_store.dart';
import 'route.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = await getApplicationSupportDirectory();
  final store = await NotesStore.open(File('${dir.path}/notes.json'));
  final site = await LocalSite.start(mcp: NotesMcp(store));
  // The tools' key, in this WebView's cookies only (local_site.dart says why).
  await WebViewCookieManager().setCookie(
    WebViewCookie(
      name: LocalSite.keyCookie,
      value: site.key,
      domain: '127.0.0.1',
      path: '/',
    ),
  );
  // Debug builds let Chrome DevTools attach to the WebView (chrome://inspect).
  if (kDebugMode && defaultTargetPlatform == TargetPlatform.android) {
    await AndroidWebViewController.enableDebugging(true);
  }
  runApp(AskApp(site: site, store: store));
}

class AskApp extends StatelessWidget {
  const AskApp({super.key, required this.site, required this.store});

  final LocalSite site;
  final NotesStore store;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Notes',
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF3B5BDB),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: const Color(0xFF3B5BDB),
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: HomeScreen(site: site, store: store),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.site, required this.store});

  final LocalSite site;
  final NotesStore store;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  late final WebViewController _chat = _chatController(widget.site.home);

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) => _onBack(didPop),
      child: Scaffold(
        appBar: AppBar(
          title: Text(_tab == 0 ? 'Notes' : 'Ask AI'),
          actions: [
            if (_tab == 1)
              IconButton(
                tooltip: 'Start again',
                icon: const Icon(Icons.refresh),
                onPressed: () => _chat.loadRequest(widget.site.home),
              ),
          ],
        ),
        // IndexedStack keeps the WebView alive between tabs, so the conversation is not reloaded.
        body: SafeArea(
          child: IndexedStack(
            index: _tab,
            children: [
              NotesScreen(store: widget.store),
              WebViewWidget(controller: _chat),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (index) => setState(() => _tab = index),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.notes_outlined),
              label: 'Notes',
            ),
            NavigationDestination(
              icon: Icon(Icons.chat_bubble_outline),
              label: 'Ask AI',
            ),
          ],
        ),
      ),
    );
  }

  // Android back walks back through the chat's own pages first (a sign in leaves some), then to Notes, then out.
  Future<void> _onBack(bool didPop) async {
    if (didPop) return;
    if (_tab == 1 && await _chat.canGoBack()) {
      await _chat.goBack();
      return;
    }
    if (_tab == 1) {
      setState(() => _tab = 0);
      return;
    }
    await SystemNavigator.pop();
  }
}

WebViewController _chatController(Uri home) {
  final controller = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setNavigationDelegate(NavigationDelegate(onNavigationRequest: _route));
  // The page loads only once the WebView is single window, so a sign in never starts in a popup.
  _singleWindow(controller).whenComplete(() => controller.loadRequest(home));
  return controller;
}

const _singleWindowChannel = MethodChannel(
  'dev.furqan.ask_webview/single_window',
);

// On Android, turns off the multiple windows webview_flutter turns on, which lose AI Connect's web sign in
// (SingleWindowPlugin.kt says how). Other platforms need nothing.
Future<void> _singleWindow(WebViewController controller) async {
  final platform = controller.platform;
  if (platform is! AndroidWebViewController) return;
  try {
    await _singleWindowChannel.invokeMethod<void>(
      'singleWindow',
      platform.webViewIdentifier,
    );
  } on PlatformException catch (error) {
    debugPrint('Could not turn multiple windows off: ${error.message}');
  }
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
