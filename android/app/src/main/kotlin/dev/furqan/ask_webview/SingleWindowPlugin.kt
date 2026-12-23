package dev.furqan.ask_webview

import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.webviewflutter.WebViewFlutterAndroidExternalApi

/**
 * Turns multiple windows off for one webview_flutter WebView, which the plugin turns on for every WebView it makes.
 *
 * With multiple windows on, `window.open` answers a new window whose first address the plugin loads in the page's own
 * WebView. A web sign in that opens in a popup then replaces the page, and the page drops it when it comes back
 * (tensorpass/aiconnect#1134). With multiple windows off, `window.open` answers the page's own window, and AI Connect
 * signs in through the page itself and finishes the sign in on its return (#439). Links with target="_blank" then
 * open in the same WebView, where the app's navigation rules and the back button handle them.
 */
class SingleWindowPlugin : FlutterPlugin {
    private var channel: MethodChannel? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, CHANNEL).also {
            it.setMethodCallHandler { call, result ->
                if (call.method != "singleWindow") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val id = (call.arguments as? Number)?.toLong()
                val webView = id?.let { WebViewFlutterAndroidExternalApi.getWebView(binding, it) }
                if (webView == null) {
                    result.error("no_webview", "No WebView has the identifier $id", null)
                    return@setMethodCallHandler
                }
                webView.settings.setSupportMultipleWindows(false)
                result.success(null)
            }
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    companion object {
        const val CHANNEL = "dev.furqan.ask_webview/single_window"
    }
}
