import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:firefly/widgets/webview_controls.dart';
import 'package:permission_handler/permission_handler.dart';

class BrowserScreen extends StatefulWidget {
  const BrowserScreen({super.key});

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  late final WebViewController _controller;
  int _loadingPercentage = 0;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) => setState(() => _loadingPercentage = 0),
          onProgress: (progress) => setState(() => _loadingPercentage = progress),
          onPageFinished: (_) => setState(() => _loadingPercentage = 100),
          onNavigationRequest: (request) => NavigationDecision.navigate,
        ),
      )
      ..loadRequest(Uri.parse('https://google.com'));

    _requestPermissions();
  }

  Future<void> _requestPermissions() async {
    await [
      Permission.camera,
      Permission.microphone,
    ].request();
  }

  void _loadUrl(String input) {
    final uri = input.startsWith('http')
        ? Uri.parse(input)
        : Uri.parse('https://www.google.com/search?q=${Uri.encodeComponent(input)}');
    _controller.loadRequest(uri);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        title: Container(
          height: 42,
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.grey[200],
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            children: [
              const Icon(Icons.search, color: Colors.grey, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _searchController,
                  style: const TextStyle(fontSize: 14),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    hintText: 'Search or enter website',
                  ),
                  onSubmitted: _loadUrl,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.bookmark_add_outlined, color: Colors.grey),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Bookmarking not yet implemented!')),
                  );
                },
              ),
            ],
          ),
        ),
        bottom: _loadingPercentage < 100
            ? PreferredSize(
                preferredSize: const Size.fromHeight(3.0),
                child: LinearProgressIndicator(
                  value: _loadingPercentage / 100.0,
                  backgroundColor: Colors.grey[200],
                  color: Colors.blueAccent,
                ),
              )
            : null,
      ),
      body: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
        child: WebViewWidget(controller: _controller),
      ),
      bottomNavigationBar: BottomAppBar(
        color: Colors.white,
        child: WebViewControls(controller: _controller),
      ),
    );
  }
}