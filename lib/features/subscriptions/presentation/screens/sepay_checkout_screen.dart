import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:finmate/features/subscriptions/domain/subscriptions.dart';

/// Trang tự POST form đã ký sang SePay, giữ nguyên thứ tự trường.
String sepayFormHtml(CheckoutFormEntity form) {
  const escape = HtmlEscape(HtmlEscapeMode.attribute);
  final inputs = form.fields.entries
      .map((e) => '<input type="hidden" name="${escape.convert(e.key)}" value="${escape.convert(e.value)}">')
      .join();
  return '<!doctype html><meta charset="utf-8"><body onload="document.forms[0].submit()">'
      '<form method="post" action="${escape.convert(form.actionUrl)}">$inputs</form></body>';
}

/// 'success' | 'error' | 'cancel' nếu [url] là địa chỉ SePay quay về (lấy từ `success_url`), ngược lại null.
String? sepayReturnStatus(String url, CheckoutFormEntity form) {
  final back = Uri.tryParse(form.fields['success_url'] ?? '');
  final uri = Uri.tryParse(url);
  if (back == null || uri == null || uri.host != back.host || uri.path != back.path) return null;
  return uri.queryParameters['status'];
}

class SepayCheckoutScreen extends StatefulWidget {
  const SepayCheckoutScreen({super.key, required this.form});

  final CheckoutFormEntity form;

  @override
  State<SepayCheckoutScreen> createState() => _SepayCheckoutScreenState();
}

class _SepayCheckoutScreenState extends State<SepayCheckoutScreen> {
  late final WebViewController _controller;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (request) {
          if (_finish(request.url)) return NavigationDecision.prevent;
          final scheme = Uri.tryParse(request.url)?.scheme;
          if (const ['http', 'https', 'about', 'data'].contains(scheme)) return NavigationDecision.navigate;
          // Nút "mở app ngân hàng" dùng scheme riêng, WebView không tự mở được
          final uri = Uri.tryParse(request.url);
          if (uri != null) launchUrl(uri, mode: LaunchMode.externalApplication).catchError((Object _) => false);
          return NavigationDecision.prevent;
        },
        // Chuyển hướng sau POST có thể không đi qua onNavigationRequest
        onPageStarted: _finish,
      ))
      ..loadHtmlString(sepayFormHtml(widget.form));
  }

  bool _finish(String url) {
    final status = sepayReturnStatus(url, widget.form);
    if (status == null) return false;
    if (!_done && mounted) {
      _done = true;
      Navigator.of(context).pop(status);
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Thanh toán SePay')),
        body: SafeArea(child: WebViewWidget(controller: _controller)),
      );
}
