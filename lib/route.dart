// Where a navigation from the chat page goes: the WebView keeps web pages, the system opens the rest.
enum LinkTarget { webView, system, drop }

const _webSchemes = {'http', 'https', 'about', 'data', 'blob'};

LinkTarget routeOf(Uri? uri) {
  if (uri == null || uri.scheme.isEmpty) return LinkTarget.drop;
  // javascript: from a link is never followed, so a message cannot run script by being clicked.
  if (uri.scheme == 'javascript' || uri.scheme == 'file') {
    return LinkTarget.drop;
  }
  return _webSchemes.contains(uri.scheme)
      ? LinkTarget.webView
      : LinkTarget.system;
}
