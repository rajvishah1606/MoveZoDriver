import '../models/trip_offer_data.dart';
import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../provider/trip_provider.dart';
import '../widgets/trip_components.dart';
import '../widgets/trip_swipe_button.dart';
import '../widgets/loading_checklist_tile.dart';
import '../widgets/customer_notified_toast.dart';
import 'live_tracking_screen.dart';
import 'package:movezodriver/core/constants/common_font.dart';

class LoadingChecklistScreen extends StatefulWidget {
  const LoadingChecklistScreen({
    super.key,
    required this.tripId,
    required this.offerData,
    this.imagePicker,
  });
  final String tripId;
  final Map<String, dynamic> offerData;
  final ImagePicker? imagePicker;
  @override
  State<LoadingChecklistScreen> createState() => _LoadingChecklistScreenState();
}

class _LoadingChecklistScreenState extends State<LoadingChecklistScreen> {
  late final _picker = widget.imagePicker ?? ImagePicker();
  bool _picking = false;
  bool itemsLoaded = false;
  bool fragileItemsSecured = false;
  bool packagingComplete = false;
  bool crewReady = false;

  Future<void> _pick() async {
    if (_picking) return;
    final provider = context.read<TripProvider>();
    final remaining = 4 - provider.loadingProofs.length;
    if (remaining <= 0) return;
    setState(() => _picking = true);
    try {
      final List<XFile> images;
      if (remaining == 1) {
        final image = await _picker.pickImage(
          source: ImageSource.gallery,
          imageQuality: 55,
        );
        images = image == null ? [] : [image];
      } else {
        images = await _picker.pickMultiImage(
          imageQuality: 55,
          limit: remaining,
        );
      }
      if (!mounted) return;
      String? validationError;
      for (final image in images) {
        if (!mounted) return;
        // Validate each selection, also enforcing the cap on platforms that
        // do not honour the native picker's selection limit.
        final success = await provider.addLoadingProof(image);
        if (!success) validationError ??= provider.errorMessage;
      }
      if (mounted && validationError != null) _error(validationError);
    } catch (_) {
      if (mounted) _error('Unable to continue');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TripProvider>();
    final job = TripOfferData(
      provider.dataForTrip(widget.tripId, widget.offerData),
    );
    final required = TripOfferData(widget.offerData).needsFullChecklist;
    // A rider has no truck, blankets or crew to check.
    final light = job.isTwoWheelerJob;
    final complete =
        itemsLoaded &&
        fragileItemsSecured &&
        packagingComplete &&
        (light || crewReady) &&
        provider.loadingProofs.length >= 2;
    return TripFlowLock(
      tripId: widget.tripId,
      loadId: TripOfferData(widget.offerData).loadId,
      child: Scaffold(
        backgroundColor: colorbackground,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(25, 4, 25, 18),
            child: Column(
              children: [
                const TripPageHeader(
                  showBack: false,
                  title: 'Loading Checklist',
                  subtitle: 'Please verify all items before departing.',
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(top: 36, bottom: 20),
                    children: [
                      LoadingChecklistTile(
                        title: light
                            ? 'checklist_parcel_collected'.tr()
                            : 'Items loaded',
                        subtitle: light
                            ? 'checklist_parcel_collected_sub'.tr()
                            : job.isTruckJob
                            ? 'All cargo transferred to truck'
                            : 'checklist_loaded_vehicle'.tr(),
                        value: itemsLoaded,
                        onChanged: (v) => setState(() => itemsLoaded = v),
                      ),
                      LoadingChecklistTile(
                        title: 'Fragile items secured',
                        subtitle: light
                            ? 'checklist_fragile_safe'.tr()
                            : 'Proper strapping applied',
                        value: fragileItemsSecured,
                        onChanged: (v) =>
                            setState(() => fragileItemsSecured = v),
                      ),
                      LoadingChecklistTile(
                        title: 'Packaging complete',
                        subtitle: light
                            ? 'checklist_parcel_packed'.tr()
                            : job.isTruckJob
                            ? 'Blankets and wrap applied'
                            : 'checklist_packed_securely'.tr(),
                        value: packagingComplete,
                        onChanged: (v) => setState(() => packagingComplete = v),
                      ),
                      if (!light)
                        LoadingChecklistTile(
                          title: 'Crew ready',
                          subtitle: 'Everyone accounted for',
                          value: crewReady,
                          onChanged: (v) => setState(() => crewReady = v),
                        ),
                      const SizedBox(height: 8),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: localizeUiText('Photo Proof', context),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            TextSpan(
                              text: required
                                  ? ' (${'loading_photos_required'.tr()})'
                                  : ' (${localizeUiText('Optional, up to 4 photos of loaded goods', context)})',
                            ),
                          ],
                        ),
                        style: TextStyle(
                          fontSize: Fonts.sizeBold,
                          color: colorregulartext,
                        ),
                      ),
                      const SizedBox(height: 15),
                      Container(
                        height: 102,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: colorSurface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount:
                              provider.loadingProofs.length +
                              (provider.loadingProofs.length < 4 ? 1 : 0),
                          separatorBuilder: (_, _) => const SizedBox(width: 10),
                          itemBuilder: (_, index) {
                            if (index == provider.loadingProofs.length) {
                              return InkWell(
                                onTap: _picking ? null : _pick,
                                borderRadius: BorderRadius.circular(12),
                                child: CustomPaint(
                                  painter: _DashedBorderPainter(
                                    themed(0xFFD0D0D0),
                                  ),
                                  child: Container(
                                    width: 75,
                                    decoration: BoxDecoration(
                                      color: themed(0xFFF9F9F9),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const Icon(Icons.add, size: 20),
                                        const SizedBox(height: 6),
                                        AppLocalizedText(
                                          'Upload Media',
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontSize: Fonts.sizeRegular - 1,
                                            color: colorregulartext,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }
                            return Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.file(
                                    File(provider.loadingProofs[index].path),
                                    width: 75,
                                    height: 80,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                Positioned(
                                  right: 2,
                                  top: 2,
                                  child: InkWell(
                                    onTap: () =>
                                        provider.removeLoadingProof(index),
                                    child: const CircleAvatar(
                                      radius: 10,
                                      backgroundColor: Colors.black54,
                                      child: Icon(
                                        Icons.close,
                                        size: 13,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                if (required && !complete)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AppLocalizedText(
                      'loading_checklist_incomplete'.tr(),
                      key: const ValueKey('loading-checklist-hint'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular,
                        color: colorRegularSubText,
                      ),
                    ),
                  ),
                // No skipping a checklist the job requires.
                Visibility(
                  visible: !required,
                  child: SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton(
                      onPressed: provider.isLoading
                          ? null
                          : () => _start(skipped: true),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: colorborder),
                        foregroundColor: colorregulartext,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                      child: AppLocalizedText(
                        'skip'.tr(),
                        style: TextStyle(
                          fontSize: Fonts.sizeBold,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TripSwipeButton(
                  label: 'Start Trip',
                  loading: provider.isLoading,
                  onPressed: required && !complete ? null : _start,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Submits the (optional) checklist and starts the trip. When [skipped],
  /// unchecked items are sent as false and no loading photos are uploaded.
  Future<void> _start({bool skipped = false}) async {
    final tripProvider = context.read<TripProvider>();
    final success = await tripProvider.submitChecklistAndStart(
      tripId: widget.tripId,
      itemsLoaded: !skipped && itemsLoaded,
      fragileItemsSecured: !skipped && fragileItemsSecured,
      packagingComplete: !skipped && packagingComplete,
      crewReady: !skipped && crewReady,
      skipped: skipped,
    );
    if (!mounted) return;
    if (success) {
      // DA-23: "Your shipment is on the way".
      CustomerNotifiedToast.show(context, CustomerPush.tripStarted);
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => LiveTrackingScreen(
            tripId: widget.tripId,
            offerData: widget.offerData,
          ),
        ),
        (route) => route.isFirst,
      );
    } else {
      _error(tripProvider.errorMessage);
    }
  }

  void _error(String? message) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: AppLocalizedText(message ?? 'Unable to continue'),
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colors.red.shade700,
    ),
  );
}

/// A dashed rounded-rectangle outline (the Upload Media tile).
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)),
      );
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 10) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) => old.color != color;
}
