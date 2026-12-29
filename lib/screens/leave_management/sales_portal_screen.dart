import 'package:azista_ultra/constants/api_urls.dart';
import 'package:azista_ultra/constants/app_colors.dart';
import 'package:azista_ultra/permissions/SessionManager.dart';
import 'package:azista_ultra/utilities/common_widgets.dart';
import 'package:azista_ultra/utilities/leave_portal_crypto.dart';
import 'package:azista_ultra/utilities/wavy_app_bar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_android/webview_flutter_android.dart';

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
  bool _missingEmpId = false;
  String? _targetUrl;
  String? _landingUrl;

  @override
  void initState() {
    super.initState();
    _initPortal();
  }

  Future<void> _initPortal() async {
    final empId = await SessionManager.getPortalEmpId();

    if (!mounted) return;

    if (empId == null || empId.trim().isEmpty) {
      setState(() {
        _isInitializing = false;
        _isInitialPageLoading = false;
        _missingEmpId = true;
      });
      return;
    }

    final encryptedEmpId = LeavePortalCrypto.encryptEmpId(empId);
    final targetUrl = LeavePortalCrypto.buildLeaveOverviewUrl(
      baseUrl: AppUrls.astraLeaveOverviewUrl,
      empId: empId,
    );
    _targetUrl = targetUrl;

    debugPrint('Leave Management Emp ID: $empId');
    debugPrint('Leave Management Encrypted accessRef: $encryptedEmpId');
    debugPrint('Leave Management Full URL: $targetUrl');

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setOnConsoleMessage((JavaScriptConsoleMessage message) {
        debugPrint(
          'Leave Management Console [${message.level.name}]: ${message.message}',
        );
      })
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (int progress) {
            if (!mounted) return;
            setState(() {
              _progress = progress;
            });
          },
          onPageStarted: (String url) {
            debugPrint('Leave Management onPageStarted: $url');
            if (!mounted) return;
            setState(() {
              _errorMessage = null;
            });
          },
          onPageFinished: (String url) {
            debugPrint('Leave Management onPageFinished: $url');
            if (kDebugMode) {
              _injectDebugNetworkLogger();
            }
            if (!mounted) return;
            _landingUrl ??= url;
            setState(() {
              _isInitialPageLoading = false;
              _progress = 100;
            });
          },
          onHttpError: (HttpResponseError error) {
            debugPrint(
              'Leave Management HttpError: '
              'status=${error.response?.statusCode} '
              'url=${error.request?.uri}',
            );
          },
          onWebResourceError: (WebResourceError error) {
            debugPrint(
              'Leave Management WebResourceError: '
              'mainFrame=${error.isForMainFrame} '
              'code=${error.errorCode} '
              'type=${error.errorType} '
              'url=${error.url} '
              'desc=${error.description}',
            );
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

    final platformController = controller.platform;
    if (platformController is AndroidWebViewController) {
      await platformController.setMixedContentMode(
        MixedContentMode.compatibilityMode,
      );
      await platformController.setMediaPlaybackRequiresUserGesture(false);
      await AndroidWebViewCookieManager(
        const PlatformWebViewCookieManagerCreationParams(),
      ).setAcceptThirdPartyCookies(platformController, true);
      if (kDebugMode) {
        await AndroidWebViewController.enableDebugging(true);
      }
    }

    if (!mounted) return;

    setState(() {
      _controller = controller;
      _isInitializing = false;
    });

    await _loadPortal();
  }

  Future<void> _loadPortal() async {
    final controller = _controller;
    final targetUrl = _targetUrl;
    if (controller == null || targetUrl == null) return;

    setState(() {
      _errorMessage = null;
      _isInitialPageLoading = true;
      _progress = 0;
      _landingUrl = null;
    });

    debugPrint('Leave Management Loading URL: $targetUrl');
    await controller.loadRequest(Uri.parse(targetUrl));
  }

  Future<void> _injectDebugNetworkLogger() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      await controller.runJavaScript(r'''
(function() {
  if (window.__astraNetLoggerInstalled) return;
  window.__astraNetLoggerInstalled = true;

  function formatBody(body) {
    if (body == null) return '';
    if (typeof body === 'string') return body.slice(0, 1000);
    if (typeof FormData !== 'undefined' && body instanceof FormData) {
      var obj = {};
      body.forEach(function(v, k) {
        obj[k] = (typeof File !== 'undefined' && v instanceof File) ? ('[File:' + v.name + ']') : v;
      });
      return JSON.stringify(obj).slice(0, 1000);
    }
    if (typeof URLSearchParams !== 'undefined' && body instanceof URLSearchParams) {
      return body.toString().slice(0, 1000);
    }
    try { return JSON.stringify(body).slice(0, 1000); } catch (e) { return String(body).slice(0, 1000); }
  }

  var origOpen = XMLHttpRequest.prototype.open;
  var origSend = XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.open = function(method, url) {
    this.__astraMethod = method;
    this.__astraUrl = url;
    return origOpen.apply(this, arguments);
  };
  XMLHttpRequest.prototype.send = function(body) {
    var xhr = this;
    var reqBody = formatBody(body);
    xhr.addEventListener('loadend', function() {
      if (xhr.status === 0 || xhr.status >= 400) {
        console.error('[XHR FAIL] ' + xhr.__astraMethod + ' ' + xhr.__astraUrl + ' status=' + xhr.status + ' payload=' + reqBody + ' body=' + (xhr.responseText || '').slice(0, 500));
      } else {
        console.log('[XHR OK] ' + xhr.__astraMethod + ' ' + xhr.__astraUrl + ' status=' + xhr.status + ' payload=' + reqBody);
      }
    });
    return origSend.apply(this, arguments);
  };

  if (window.fetch) {
    var origFetch = window.fetch;
    window.fetch = function(input, init) {
      var method = (init && init.method) || 'GET';
      var url = (typeof input === 'string') ? input : (input && input.url) || '';
      var reqBody = formatBody(init && init.body);
      return origFetch.apply(this, arguments).then(function(res) {
        if (!res.ok) {
          res.clone().text().then(function(txt) {
            console.error('[FETCH FAIL] ' + method + ' ' + url + ' status=' + res.status + ' payload=' + reqBody + ' body=' + (txt || '').slice(0, 500));
          }).catch(function() {});
        } else {
          console.log('[FETCH OK] ' + method + ' ' + url + ' status=' + res.status + ' payload=' + reqBody);
        }
        return res;
      }).catch(function(err) {
        console.error('[FETCH ERR] ' + method + ' ' + url + ' payload=' + reqBody + ' err=' + err);
        throw err;
      });
    };
  }
})();
''');
    } catch (_) {}
  }

  Future<void> _handleSystemBack() async {
    final controller = _controller;
    if (controller != null && await controller.canGoBack()) {
      final currentUrl = await controller.currentUrl();
      final isAtLanding =
          currentUrl == null ||
          currentUrl == 'about:blank' ||
          currentUrl == _landingUrl ||
          currentUrl == _targetUrl;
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
            if (!_missingEmpId && _controller != null)
              IconButton(
                tooltip: "Reload",
                icon: const Icon(Icons.sync, color: AppColors.white),
                onPressed: _loadPortal,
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

    if (_missingEmpId) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.badge_outlined,
                size: 56,
                color: Colors.grey.shade500,
              ),
              const SizedBox(height: 16),
              const Text(
                "Employee ID Unavailable",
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
                    onPressed: _loadPortal,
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
