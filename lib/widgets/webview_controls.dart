import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

class WebViewControls extends StatelessWidget {
  const WebViewControls({super.key, required this.controller});

  final WebViewController controller;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: <Widget>[
        IconButton(
          icon: const Icon(Icons.arrow_back_ios),
          onPressed: () async {
            if (await controller.canGoBack()) {
              await controller.goBack();
            }
          },
        ),
        IconButton(
          icon: const Icon(Icons.arrow_forward_ios),
          onPressed: () async {
            if (await controller.canGoForward()) {
              await controller.goForward();
            }
          },
        ),
        IconButton(
          icon: const Icon(Icons.home),
          onPressed: () => controller.loadRequest(Uri.parse('https://google.com')),
        ),
        IconButton(
          icon: const Icon(Icons.refresh),
          onPressed: () => controller.reload(),
        ),
        IconButton(
          icon: const Icon(Icons.tab),
          onPressed: () {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Tabs not yet implemented!')),
            );
          },
        ),
      ],
    );
  }
}