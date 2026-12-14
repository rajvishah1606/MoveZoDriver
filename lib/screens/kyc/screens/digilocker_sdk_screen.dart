import 'dart:async';
import 'dart:convert';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/app_text_styles.dart';
import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/design_metrics.dart';
import '../../../core/services/surepass_kyc_service.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';

/// SDK callbacks are return signals, never evidence of verified KYC.
class DigilockerSdkScreen extends StatefulWidget {
  const DigilockerSdkScreen({super.key, required this.session});
  final DigilockerSession session;
  @override
  State<DigilockerSdkScreen> createState() => _DigilockerSdkScreenState();
}

class _DigilockerSdkScreenState extends State<DigilockerSdkScreen> {
  int? _popup;
  bool _popupTrusted = false;
  Timer? _expiry;
  bool _returned = false;
  bool _failed = false;
  bool _ready = false;
  double _sdkHeight = 64;
  InAppWebViewController? _controller;

  /// DigiLocker ends its flow by loading a URL with `redirect=true`. Like
  /// the SDK callbacks, it only means "come back"; the KYC screen then reads
  /// the real status from the server.
  static bool _isReturnUrl(Uri? url) =>
      url?.queryParameters['redirect']?.toLowerCase() == 'true';

  void _finish() {
    if (!mounted || _returned) return;
    _returned = true;
    Navigator.pop(context);
  }

  @override
  void initState() {
    super.initState();
    final remaining = widget.session.expiresAt.difference(DateTime.now());
    _expiry = Timer(remaining.isNegative ? Duration.zero : remaining, _finish);
  }

  @override
  void dispose() {
    _expiry?.cancel();
    super.dispose();
  }

  WebUri get _baseUrl => WebUri('${Uri.parse(ApiEndpoints.baseUrl).origin}/');

  Future<void> _retry() async {
    setState(() {
      _failed = false;
      _ready = false;
    });
    await _controller?.loadData(data: _html, baseUrl: _baseUrl);
  }

  String get _html {
    final token = jsonEncode(widget.session.sdkToken).replaceAll('<', r'<');
    final gateway = jsonEncode(widget.session.gateway);
    final title = jsonEncode('surepass_start'.tr()).replaceAll('<', r'<');
    // The page holds only the SDK button; the screen around it is Flutter.
    return '''<!doctype html><html><head><meta name="viewport" content="width=device-width, initial-scale=1">
<style>html,body{margin:0;padding:0;background:transparent;font-family:system-ui}
#sdk button{width:100%;font-weight:700;font-size:15px}</style></head>
<body><div id="sdk"></div><script>
function notify(name,arg){
 if(window.flutter_inappwebview){window.flutter_inappwebview.callHandler(name,arg);}
 else{window.addEventListener('flutterInAppWebViewPlatformReady',function(){window.flutter_inappwebview.callHandler(name,arg);},{once:true});}
}
function returned(){notify('sdkReturn');}
function failed(){notify('sdkError');}
// The pinned SDK accepts messages without checking their origin. Reject other origins.
window.addEventListener('message',function(e){
 if(e.origin!=='https://digilocker-sdk.notbot.in'){e.stopImmediatePropagation();}
},true);
function reportHeight(){notify('sdkHeight',document.getElementById('sdk').scrollHeight);}
function init(){if(!window.DigiboostSdk){failed();return;}
window.DigiboostSdk({gateway:$gateway,token:$token,selector:'#sdk',title:$title,
style:{backgroundColor:'#1648ff',padding:'16px',borderRadius:'12px',width:'100%'},onSuccess:returned,onFailure:returned});
if(window.ResizeObserver){new ResizeObserver(reportHeight).observe(document.getElementById('sdk'));}
reportHeight();notify('sdkReady');}
</script><script src="https://cdn.jsdelivr.net/gh/surepassio/surepass-digiboost-web-sdk@1.1.8/index.min.js" onload="init()" onerror="failed()"></script></body></html>''';
  }

  InAppWebViewSettings get _settings => InAppWebViewSettings(
    javaScriptEnabled: true,
    javaScriptCanOpenWindowsAutomatically: true,
    supportMultipleWindows: true,
    useShouldOverrideUrlLoading: true,
    incognito: true,
    isInspectable: false,
    transparentBackground: true,
    disableVerticalScroll: true,
    disableHorizontalScroll: true,
  );

  Widget get _sdkView => SizedBox(
    height: _sdkHeight,
    child: Stack(
      children: [
        InAppWebView(
          initialData: InAppWebViewInitialData(data: _html, baseUrl: _baseUrl),
          initialSettings: _settings,
          onWebViewCreated: (controller) {
            _controller = controller;
            controller.addJavaScriptHandler(
              handlerName: 'sdkReturn',
              callback: (_) {
                _finish();
                return null;
              },
            );
            controller.addJavaScriptHandler(
              handlerName: 'sdkError',
              callback: (_) {
                if (mounted) setState(() => _failed = true);
                return null;
              },
            );
            controller.addJavaScriptHandler(
              handlerName: 'sdkReady',
              callback: (_) {
                if (mounted) setState(() => _ready = true);
                return null;
              },
            );
            controller.addJavaScriptHandler(
              handlerName: 'sdkHeight',
              callback: (args) {
                final height = args.isEmpty ? null : args.first;
                if (height is num && height > 0 && mounted) {
                  setState(() => _sdkHeight = height.toDouble().clamp(48, 240));
                }
                return null;
              },
            );
          },
          onCreateWindow: (_, action) async {
            final uri = action.request.url;
            // Android may not supply the popup URL until its first navigation.
            if (_popup != null ||
                (uri != null &&
                    uri.toString() != 'about:blank' &&
                    (uri.scheme != 'https' ||
                        uri.host != 'digilocker-sdk.notbot.in'))) {
              return false;
            }
            if (!mounted) return false;
            _popupTrusted = false;
            setState(() => _popup = action.windowId);
            return true;
          },
          shouldOverrideUrlLoading: (_, action) async {
            if (_isReturnUrl(action.request.url)) _finish();
            return NavigationActionPolicy.CANCEL;
          },
        ),
        // Placeholder until the SDK has drawn its button.
        if (!_ready)
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: vehicleSelectedCardColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: colorsecondary,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: colorbackground,
    appBar: CommonAppBar(title: 'surepass_title'.tr()),
    body: SafeArea(
      child: Stack(
        children: [
          DigilockerVerifyLayout(
            expiresAt: widget.session.expiresAt,
            sdk: _sdkView,
            failed: _failed,
            onRetry: _retry,
          ),
          if (_popup != null)
            Positioned.fill(
              child: ColoredBox(
                color: colorSurface,
                child: InAppWebView(
                  key: ValueKey(_popup),
                  windowId: _popup,
                  initialSettings: _settings.copy()
                    ..transparentBackground = false
                    ..disableVerticalScroll = false
                    ..disableHorizontalScroll = false,
                  shouldOverrideUrlLoading: (_, action) async {
                    final url = action.request.url;
                    if (_isReturnUrl(url)) {
                      _finish();
                      return NavigationActionPolicy.CANCEL;
                    }
                    return url.toString() == 'about:blank' ||
                            (url?.scheme == 'https' &&
                                (_popupTrusted ||
                                    url?.host == 'digilocker-sdk.notbot.in'))
                        ? NavigationActionPolicy.ALLOW
                        : NavigationActionPolicy.CANCEL;
                  },
                  onLoadStart: (controller, url) async {
                    if (url == null || url.toString() == 'about:blank') return;
                    if (_isReturnUrl(url)) {
                      await controller.stopLoading();
                      _finish();
                      return;
                    }
                    if (url.scheme != 'https' ||
                        (!_popupTrusted &&
                            url.host != 'digilocker-sdk.notbot.in')) {
                      await controller.stopLoading();
                      if (mounted) {
                        setState(() {
                          _popup = null;
                          _failed = true;
                        });
                      }
                      return;
                    }
                    _popupTrusted = true;
                  },
                  // The redirect page itself may fail to load (Android logs
                  // onReceivedError); it still means DigiLocker is done.
                  onReceivedError: (_, request, _) {
                    if (request.isForMainFrame != false &&
                        _isReturnUrl(request.url)) {
                      _finish();
                    }
                  },
                  onCloseWindow: (_) {
                    if (mounted) setState(() => _popup = null);
                  },
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class DigilockerVerifyLayout extends StatelessWidget {
  const DigilockerVerifyLayout({
    super.key,
    required this.expiresAt,
    required this.sdk,
    this.failed = false,
    this.onRetry,
  });

  final DateTime expiresAt;
  final Widget sdk;
  final bool failed;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        DesignMetrics.pageGutter,
        16,
        DesignMetrics.pageGutter,
        24,
      ),
      children: [
        _Hero(expiresAt: expiresAt),
        const SizedBox(height: 16),
        const _Steps(),
        const SizedBox(height: 16),
        // Kept alive while failed so Retry can reload the same WebView.
        Offstage(offstage: failed, child: sdk),
        if (failed) _SdkError(onRetry: onRetry),
        const SizedBox(height: 16),
        const _TrustNote(),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.expiresAt});
  final DateTime expiresAt;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: primaryGradient,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: colorsecondary.withValues(alpha: 0.18),
            blurRadius: 24,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: colorWhite.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: AppIcon(
                  CommonImages.verified,
                  color: colorWhite,
                  size: 26,
                ),
              ),
              const Spacer(),
              _ExpiryPill(expiresAt: expiresAt),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'digilocker_hero_title'.tr(),
            style: AppTextStyles.bold.copyWith(
              color: colorWhite,
              fontSize: Fonts.sizeHeading,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'digilocker_hero_desc'.tr(),
            style: AppTextStyles.regular.copyWith(
              color: colorWhite.withValues(alpha: 0.85),
              fontSize: Fonts.sizeRegular,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _DocChip(icon: Icons.fingerprint_rounded, label: 'aadhaar'.tr()),
              _DocChip(icon: Icons.credit_card_rounded, label: 'pan'.tr()),
              _DocChip(
                icon: Icons.badge_outlined,
                label: 'driving_licence'.tr(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DocChip extends StatelessWidget {
  const _DocChip({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colorWhite.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colorWhite.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: colorWhite),
          const SizedBox(width: 5),
          Text(
            label,
            style: AppTextStyles.bold.copyWith(
              color: colorWhite,
              fontSize: Fonts.sizeRegular,
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpiryPill extends StatefulWidget {
  const _ExpiryPill({required this.expiresAt});
  final DateTime expiresAt;

  @override
  State<_ExpiryPill> createState() => _ExpiryPillState();
}

class _ExpiryPillState extends State<_ExpiryPill> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.expiresAt.difference(DateTime.now());
    final seconds = left.isNegative ? 0 : left.inSeconds;
    final time =
        '${(seconds ~/ 60).toString().padLeft(2, '0')}:'
        '${(seconds % 60).toString().padLeft(2, '0')}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(CommonImages.Clock_Circle, size: 14, color: colorsecondary),
          const SizedBox(width: 4),
          Text(
            'digilocker_session_expires'.tr(args: [time]),
            style: AppTextStyles.bold.copyWith(
              color: colorsecondary,
              fontSize: Fonts.sizeRegular,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps();

  static const _steps = [
    'digilocker_step_tap',
    'digilocker_step_login',
    'digilocker_step_allow',
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(DesignMetrics.cardRadius),
        border: Border.all(color: colorAppBarButtonBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('digilocker_how_it_works'.tr(), style: AppTextStyles.bold),
          const SizedBox(height: 14),
          for (var i = 0; i < _steps.length; i++)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: vehicleSelectedCardColor,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: colorsecondary.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          '${i + 1}',
                          style: AppTextStyles.bold.copyWith(
                            color: colorsecondary,
                            fontSize: Fonts.sizeRegular,
                          ),
                        ),
                      ),
                      // Line joining this step to the next.
                      if (i < _steps.length - 1)
                        Expanded(
                          child: Container(
                            width: 2,
                            margin: const EdgeInsets.symmetric(vertical: 3),
                            color: colorsecondary.withValues(alpha: 0.15),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: 5,
                        bottom: i < _steps.length - 1 ? 18 : 0,
                      ),
                      child: Text(
                        _steps[i].tr(),
                        style: AppTextStyles.regular.copyWith(
                          color: colorregulartext,
                          fontSize: Fonts.sizeRegular,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SdkError extends StatelessWidget {
  const _SdkError({this.onRetry});
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: themed(0xFFFFF4F4),
        borderRadius: BorderRadius.circular(DesignMetrics.cardRadius),
        border: Border.all(color: error.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.wifi_off_rounded, color: error, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'surepass_sdk_error'.tr(),
                  style: AppTextStyles.regular.copyWith(
                    color: colorregulartext,
                    fontSize: Fonts.sizeRegular,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          MovezoPrimaryButton(
            label: 'retry'.tr(),
            icon: Icons.refresh_rounded,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}

class _TrustNote extends StatelessWidget {
  const _TrustNote();

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.lock_outline_rounded, size: 16, color: colorGreen),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'digilocker_secure_note'.tr(),
            style: AppTextStyles.regular.copyWith(height: 1.45),
          ),
        ),
      ],
    );
  }
}
