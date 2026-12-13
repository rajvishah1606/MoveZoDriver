import 'dart:async';
import 'dart:convert';

import 'package:android_intent_plus/android_intent.dart';
import 'package:android_intent_plus/flag.dart';
import 'package:flutter/material.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/shared_preferences.dart';
import '../../../core/constants/design_metrics.dart';

/// The request popup drawn over other apps while the app is in the
/// background (Figma "New Request": fare, shipment summary, pickup and drop,
/// facts, Decline / Accept Job). It runs in its own small Flutter engine
/// (`overlayMain`), so it uses plain colours and English text only. The
/// customer is never shown.
class RequestOverlayApp extends StatelessWidget {
  const RequestOverlayApp({super.key});

  @override
  Widget build(BuildContext context) => const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Material(color: Colors.transparent, child: RequestOverlayCard()),
  );
}

class RequestOverlayCard extends StatefulWidget {
  const RequestOverlayCard({super.key});

  @override
  State<RequestOverlayCard> createState() => _RequestOverlayCardState();
}

class _RequestOverlayCardState extends State<RequestOverlayCard> {
  static const _blue = Color(0xFF1F3FE0);
  static const _ink = Color(0xFF1E2025);
  static const _grey = Color(0xFF6B6F78);

  StreamSubscription<dynamic>? _subscription;
  Timer? _tick;
  Map<String, dynamic> _data = const {};
  Map<String, dynamic> _push = const {};
  bool _answering = false;

  @override
  void initState() {
    super.initState();
    _subscription = FlutterOverlayWindow.overlayListener.listen(_receive);
    _tick = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!mounted) return;
      if (_data.isNotEmpty && _secondsLeft <= 0) {
        unawaited(FlutterOverlayWindow.closeOverlay());
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  void _receive(dynamic event) {
    try {
      final decoded = event is String ? jsonDecode(event) : event;
      if (decoded is! Map) return;
      setState(() {
        _data = Map<String, dynamic>.from(decoded['overlay'] as Map? ?? {});
        _push = Map<String, dynamic>.from(decoded['push'] as Map? ?? {});
      });
    } catch (_) {
      // Not a request: ignore.
    }
  }

  int get _secondsLeft {
    final at = int.tryParse('${_data['expiresAt'] ?? ''}');
    if (at == null) return 28;
    final left = DateTime.fromMillisecondsSinceEpoch(
      at,
    ).difference(DateTime.now());
    return left.inSeconds < 0 ? 0 : left.inSeconds;
  }

  String _text(String key) {
    final value = '${_data[key] ?? ''}'.trim();
    return value == 'null' ? '' : value;
  }

  /// Brings the app up (the popup there finishes the answer).
  Future<void> _openApp() async {
    await const AndroidIntent(
      action: 'android.intent.action.MAIN',
      category: 'android.intent.category.LAUNCHER',
      package: 'com.movezo.partner',
      componentName: 'com.movezo.partner.MainActivity',
      flags: [Flag.FLAG_ACTIVITY_NEW_TASK, Flag.FLAG_ACTIVITY_SINGLE_TOP],
    ).launch();
  }

  Future<void> _answer(String action) async {
    if (_answering) return;
    setState(() => _answering = true);
    final loadId = _text('loadId');
    try {
      if (action == 'reject') {
        // Declining needs no screen: sent from here.
        if (loadId.isNotEmpty) {
          await ApiService().post(ApiEndpoints.rejectLoad(loadId), {
            'reason': 'not_interested',
          }, requiresAuth: true);
        }
      } else {
        await AppPreferences.setPendingOverlayAction(
          jsonEncode({
            'action': action,
            'loadId': loadId,
            'push': _push,
            'at': DateTime.now().millisecondsSinceEpoch,
          }),
        );
        await _openApp();
      }
    } catch (_) {
      // Declining failed: the request simply runs out.
    }
    await FlutterOverlayWindow.closeOverlay();
  }

  Widget _fact(IconData icon, String label) => Expanded(
    child: Column(
      children: [
        Icon(icon, size: 22, color: _ink),
        const SizedBox(height: 4),
        Text(
          label.isEmpty ? '—' : label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14, color: _ink),
        ),
      ],
    ),
  );

  Widget _stop(
    Color dot,
    String label,
    String place, {
    required bool first,
  }) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The line joins the pickup dot to the drop dot.
        SizedBox(
          width: 12,
          child: Column(
            children: [
              if (first) const SizedBox(height: 5),
              if (!first)
                Expanded(
                  child: Container(width: 1.5, color: const Color(0xFFE3E3E3)),
                ),
              CircleAvatar(radius: 6, backgroundColor: dot),
              if (first)
                Expanded(
                  child: Container(width: 1.5, color: const Color(0xFFE3E3E3)),
                ),
              if (!first) const SizedBox(height: 5),
            ],
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!first) const Divider(height: 22),
              Text(label, style: const TextStyle(fontSize: 13, color: _grey)),
              Text(
                place.isEmpty ? '—' : place,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  height: 1.2,
                  color: _ink,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final left = _secondsLeft;
    final clock =
        '${(left ~/ 60).toString().padLeft(2, '0')}:'
        '${(left % 60).toString().padLeft(2, '0')}';
    final loaders = int.tryParse('${_data['loaders'] ?? 0}') ?? 0;
    final isBid = _data['isBid'] == true;
    final summary = [
      _text('vehicle'),
      _text('capacity'),
      if (_text('type').isNotEmpty) 'Shipment Type ${_text('type')}',
    ].where((part) => part.isNotEmpty).join(' • ');
    return Container(
      color: const Color(0x99000000),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Container(
        key: const ValueKey('overlay-request-card'),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: const Color(0xFFFAFAFA),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _blue),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF2744F5), Color(0xFF1F33C4)],
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.timer_outlined, color: Colors.white),
                  const SizedBox(width: 8),
                  Text(
                    clock,
                    style: const TextStyle(
                      fontSize: 24,
                      color: Colors.white,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const Spacer(),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text(
                        'EST. EARNING',
                        style: TextStyle(fontSize: 12, color: Colors.white70),
                      ),
                      Text(
                        _text('fare').isEmpty ? '—' : '₹${_text('fare')}',
                        style: const TextStyle(
                          fontSize: 30,
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Summary of Shipment',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                          if (summary.isNotEmpty)
                            Text(
                              summary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: _grey,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          _text('orderId'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                        ),
                        Container(
                          margin: const EdgeInsets.only(top: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE1E6FF),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: const Text(
                            'New Request',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _blue,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Column(
                children: [
                  _stop(_blue, 'Pickup', _text('pickup'), first: true),
                  _stop(
                    const Color(0xFFB3261E),
                    'Drop-off',
                    _text('drop'),
                    first: false,
                  ),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.fromLTRB(14, 16, 14, 0),
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F1F1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE6E6E6)),
              ),
              child: Row(
                children: [
                  _fact(Icons.alt_route_rounded, _text('distance')),
                  _fact(Icons.local_shipping_outlined, _text('vehicle')),
                  _fact(Icons.payments_outlined, _text('payment')),
                  _fact(
                    Icons.person_outline_rounded,
                    loaders > 0
                        ? '$loaders Loader${loaders == 1 ? '' : 's'}'
                        : '',
                  ),
                ],
              ),
            ),
            if (_text('pickupTime').isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Pick-Up Time',
                      style: TextStyle(fontSize: 12, color: _grey),
                    ),
                    Text(
                      _text('pickupTime'),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _blue,
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const ValueKey('overlay-decline'),
                      onPressed: _answering ? null : () => _answer('reject'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        foregroundColor: _ink,
                        side: const BorderSide(color: Color(0xFFDADADA)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            DesignMetrics.buttonRadius,
                          ),
                        ),
                      ),
                      child: const Text(
                        'Decline',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('overlay-accept'),
                      onPressed: _answering ? null : () => _answer('accept'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        backgroundColor: _blue,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            DesignMetrics.buttonRadius,
                          ),
                        ),
                      ),
                      child: Text(
                        isBid ? 'Send Bid' : 'Accept Job',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              key: const ValueKey('overlay-view-detail'),
              onPressed: _answering ? null : () => _answer('open'),
              child: const Text(
                'View Detail',
                style: TextStyle(
                  decoration: TextDecoration.underline,
                  color: _blue,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            LinearProgressIndicator(
              value: (left / 28).clamp(0.0, 1.0),
              minHeight: 5,
              color: _blue,
              backgroundColor: const Color(0xFFE6E6E6),
            ),
          ],
        ),
      ),
    );
  }
}
