import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../data/human_check.dart';
import '../l10n/l10n.dart';
import '../theme.dart';
import 'controls.dart';

/// Cloudflare Turnstile, shown in a small window over the app.
///
/// The page is made here and shown as if it came from [host]; that name must be
/// in the widget's hostname list in the Cloudflare dashboard. Nothing has to be
/// hosted there. Usually no box appears and the window closes by itself within
/// a second or two; when Cloudflare is unsure, the person taps a box.
class TurnstileCheck implements HumanCheck {
  TurnstileCheck({
    required this.siteKey,
    required this.host,
    required this.navigator,
  });

  final String siteKey;
  final String host;
  final GlobalKey<NavigatorState> navigator;

  @override
  Future<String?> token() async {
    final context = navigator.currentContext;
    if (context == null) return null;
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _TurnstileDialog(siteKey: siteKey, host: host),
    );
  }
}

/// The page that runs Turnstile. Every message goes to the app through the
/// "Voxora" channel as "token:…", "error:…" or "expired".
String turnstilePage(String siteKey) {
  // Written as a JavaScript string that cannot end the <script> block.
  final key = jsonEncode(siteKey).replaceAll('<', r'\u003c');
  return '''<!DOCTYPE html>
<html><head>
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>html,body{margin:0;padding:0;background:transparent;}#box{display:flex;justify-content:center;}</style>
<script>
function send(m){ if (window.Voxora) Voxora.postMessage(m); }
function start(){
  turnstile.render('#box', {
    sitekey: $key,
    appearance: 'interaction-only',
    callback: function(t){ send('token:' + t); },
    'error-callback': function(e){ send('error:' + e); return true; },
    'expired-callback': function(){ send('expired'); },
    'timeout-callback': function(){ send('error:timeout'); }
  });
}
</script>
<script src="https://challenges.cloudflare.com/turnstile/v0/api.js?onload=start&render=explicit" async defer onerror="send('error:script')"></script>
</head><body><div id="box"></div></body></html>''';
}

/// What a message from the page means for the window.
sealed class TurnstileMessage {
  const TurnstileMessage();

  static TurnstileMessage? read(String text) {
    if (text.startsWith('token:') && text.length > 6) {
      return TurnstileToken(text.substring(6));
    }
    if (text.startsWith('error:')) return const TurnstileFailed();
    if (text == 'expired') return const TurnstileFailed();
    return null;
  }
}

class TurnstileToken extends TurnstileMessage {
  const TurnstileToken(this.token);
  final String token;
}

class TurnstileFailed extends TurnstileMessage {
  const TurnstileFailed();
}

class _TurnstileDialog extends StatefulWidget {
  const _TurnstileDialog({required this.siteKey, required this.host});

  final String siteKey;
  final String host;

  @override
  State<_TurnstileDialog> createState() => _TurnstileDialogState();
}

class _TurnstileDialogState extends State<_TurnstileDialog> {
  late final WebViewController _web;
  Timer? _giveUp;
  bool _done = false;

  String get _base => 'https://${widget.host}/';

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0x00000000))
      ..addJavaScriptChannel(
        'Voxora',
        onMessageReceived: (m) => _heard(m.message),
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          // Only the page itself and Cloudflare's own frames may load; a tap
          // on a link inside the box must not open another site here.
          onNavigationRequest: (request) {
            final url = request.url;
            final allowed =
                url.startsWith(_base) ||
                url.startsWith('https://challenges.cloudflare.com/') ||
                url == 'about:blank';
            return allowed
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
        ),
      )
      ..loadHtmlString(turnstilePage(widget.siteKey), baseUrl: _base);
    // Cloudflare answers within seconds; a box left untouched should not keep
    // the app waiting for ever.
    _giveUp = Timer(const Duration(seconds: 90), () => _close(null));
  }

  void _heard(String text) {
    switch (TurnstileMessage.read(text)) {
      case TurnstileToken(:final token):
        _close(token);
      case TurnstileFailed():
        _close(null);
      case null:
        break;
    }
  }

  void _close(String? token) {
    if (_done || !mounted) return;
    _done = true;
    _giveUp?.cancel();
    Navigator.of(context).pop(token);
  }

  @override
  void dispose() {
    _giveUp?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      backgroundColor: VoxColors.paper,
      scrollable: true,
      title: Text(
        l10n.humanCheckTitle,
        style: voxText(22, weight: FontWeight.w700),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.humanCheckHint, style: voxText(17)),
          const SizedBox(height: 12),
          SizedBox(height: 80, child: WebViewWidget(controller: _web)),
          const SizedBox(height: 12),
          VoxButton(
            label: l10n.cancel,
            tone: ButtonTone.outline,
            height: 56,
            fontSize: 19,
            onTap: () => _close(null),
          ),
        ],
      ),
    );
  }
}
