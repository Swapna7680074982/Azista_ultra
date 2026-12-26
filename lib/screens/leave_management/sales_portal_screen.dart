import 'dart:convert';

import 'package:azista_ultra/constants/api_urls.dart';
import 'package:azista_ultra/constants/app_colors.dart';
import 'package:azista_ultra/permissions/SessionManager.dart';
import 'package:azista_ultra/utilities/common_widgets.dart';
import 'package:azista_ultra/utilities/wavy_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

class SalesPortalScreen extends StatefulWidget {
  const SalesPortalScreen({super.key});

  @override
  State<SalesPortalScreen> createState() => _SalesPortalScreenState();
}

class _SalesPortalScreenState extends State<SalesPortalScreen> {
  WebViewController? _controller;
  bool _isInitializing = true;
  bool _isInitialPageLoading = true;
  int _progress = 0;
  String? _errorMessage;
  bool _missingCredentials = false;
  bool _hasPostedForm = false;
  String? _empId;
  String? _password;
  String? _landingUrl;

  @override
  void initState() {
    super.initState();
    _initPortal();
  }

  Future<void> _initPortal() async {
    final empId = await SessionManager.getPortalEmpId();
    final password = await SessionManager.getPortalPassword();

    if (!mounted) return;

    if (empId == null ||
        empId.isEmpty ||
        password == null ||
        password.isEmpty) {
      setState(() {
        _isInitializing = false;
        _isInitialPageLoading = false;
        _missingCredentials = true;
      });
      return;
    }

    _empId = empId;
    _password = password;

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (int progress) {
            if (!mounted) return;
            setState(() {
              _progress = progress;
            });
          },
          onPageStarted: (String url) {
            if (!mounted) return;
            setState(() {
              _errorMessage = null;
            });
          },
          onPageFinished: (String url) {
            if (!mounted) return;
            final isBootstrapPage =
                url == 'about:blank' ||
                url == AppUrls.salesPortalBaseUrl ||
                url == '${AppUrls.salesPortalBaseUrl}/';

            if (!_hasPostedForm && isBootstrapPage) {
              _hasPostedForm = true;
              return;
            }

            _landingUrl ??= url;
            setState(() {
              _isInitialPageLoading = false;
              _progress = 100;
            });
          },
          onWebResourceError: (WebResourceError error) {
            if (error.isForMainFrame != true) return;
            if (!mounted) return;
            setState(() {
              _isInitialPageLoading = false;
              _errorMessage =
                  error.description.isNotEmpty
                      ? error.description
                      : 'Unable to load Leave Management portal.';
            });
          },
          onNavigationRequest: (NavigationRequest request) async {
            final uri = Uri.tryParse(request.url);
            if (uri != null && uri.scheme != 'http' && uri.scheme != 'https') {
              if (await canLaunchUrl(uri)) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              }
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      );

    setState(() {
      _controller = controller;
      _isInitializing = false;
    });

    await _submitPortalPostForm();
  }

  Future<void> _submitPortalPostForm() async {
    final controller = _controller;
    final empId = _empId;
    final password = _password;
    if (controller == null || empId == null || password == null) return;

    setState(() {
      _errorMessage = null;
      _isInitialPageLoading = true;
      _progress = 0;
      _hasPostedForm = false;
      _landingUrl = null;
    });

    const escape = HtmlEscape(HtmlEscapeMode.attribute);
    final escapedAction = escape.convert(AppUrls.salesPortalUtilities);
    final escapedEmpId = escape.convert(empId);
    final escapedPassword = escape.convert(password);

    final html = '''
<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Leave Management</title>
</head>
<body>
  <form id="salesPortalForm" method="POST" action="$escapedAction">
    <input type="hidden" name="iconnect" value="true" />
    <input type="hidden" name="employeecode" value="$escapedEmpId" />
    <input type="hidden" name="password" value="$escapedPassword" />
  </form>
  <script>
    document.getElementById('salesPortalForm').submit();
  </script>
</body>
</html>
''';

    await controller.loadHtmlString(
      html,
      baseUrl: AppUrls.salesPortalBaseUrl,
    );
  }

  Future<void> _handleSystemBack() async {
    final controller = _controller;
    if (controller != null && await controller.canGoBack()) {
      final currentUrl = await controller.currentUrl();
      final isAtLanding =
          currentUrl == null ||
          currentUrl == 'about:blank' ||
          currentUrl == _landingUrl ||
          currentUrl == AppUrls.salesPortalBaseUrl ||
          currentUrl == '${AppUrls.salesPortalBaseUrl}/';
      if (!isAtLanding) {
        await controller.goBack();
        return;
      }
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  void _navigateBackToHome() {
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, dynamic result) async {
        if (didPop) return;
        await _handleSystemBack();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: WavyAppBar(
          title: "LEAVE MANAGEMENT",
          leading: IconButton(
            tooltip: "Back",
            icon: const Icon(Icons.arrow_back, color: AppColors.white),
            onPressed: _navigateBackToHome,
          ),
          actions: [
            if (!_missingCredentials && _controller != null)
              IconButton(
                tooltip: "Reload",
                icon: const Icon(Icons.sync, color: AppColors.white),
                onPressed: _submitPortalPostForm,
              ),
            const SizedBox(width: 4),
          ],
        ),
        body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_isInitializing) {
      return const Center(
        child: LogoProgressIndicator(message: "Opening Leave Management..."),
      );
    }

    if (_missingCredentials) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.lock_clock_outlined,
                size: 56,
                color: Colors.grey.shade500,
              ),
              const SizedBox(height: 16),
              const Text(
                "Session Credentials Unavailable",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                "Please log out and log in again to open Leave Management.",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey.shade600,
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.button,
                  foregroundColor: AppColors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: _navigateBackToHome,
                icon: const Icon(Icons.arrow_back, size: 18),
                label: const Text("Back to Home"),
              ),
            ],
          ),
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline,
                size: 56,
                color: Colors.red.shade400,
              ),
              const SizedBox(height: 16),
              const Text(
                "Unable to Load Portal",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade600,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: _navigateBackToHome,
                    icon: const Icon(Icons.arrow_back, size: 18),
                    label: const Text("Back"),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.button,
                      foregroundColor: AppColors.white,
                    ),
                    onPressed: _submitPortalPostForm,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text("Retry"),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return Stack(
      children: [
        if (_controller != null) WebViewWidget(controller: _controller!),
        if (_progress < 100 && !_isInitialPageLoading)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              value: _progress > 0 ? _progress / 100 : null,
              color: AppColors.primary,
              backgroundColor: Colors.grey.shade200,
              minHeight: 3,
            ),
          ),
        if (_isInitialPageLoading)
          const ColoredBox(
            color: Colors.white,
            child: Center(
              child: LogoProgressIndicator(
                message: "Connecting to Leave Management...",
              ),
            ),
          ),
      ],
    );
  }
}
