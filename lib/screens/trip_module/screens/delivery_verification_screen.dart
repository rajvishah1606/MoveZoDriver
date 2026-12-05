import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'dart:async';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/widgets/in_app_camera.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/routes/app_pages.dart';
import '../../../core/services/shared_preferences.dart';
import '../../driver/provider/driver_socket_provider.dart';
import '../models/trip_offer_data.dart';
import '../provider/trip_provider.dart';
import '../widgets/trip_components.dart';
import '../widgets/trip_swipe_button.dart';
import '../widgets/customer_notified_toast.dart';
import '../widgets/receiver_trip_card.dart';
import '../widgets/loading_checklist_tile.dart';
import '../widgets/signature_pad.dart';
import 'delivery_earnings_screen.dart';
import 'post_delivery_payment_screen.dart';
import 'package:movezodriver/core/constants/common_font.dart';

class DeliveryVerificationScreen extends StatefulWidget {
  const DeliveryVerificationScreen({
    super.key,
    required this.tripId,
    required this.offerData,
  });

  final String tripId;
  final Map<String, dynamic> offerData;

  @override
  State<DeliveryVerificationScreen> createState() =>
      _DeliveryVerificationScreenState();
}

class _DeliveryVerificationScreenState
    extends State<DeliveryVerificationScreen> {
  /// Photo proof: 2–4 photos of the unloaded goods.
  static const maxPhotos = 4;

  /// Unload checklist (as designed).
  bool _itemsUnloaded = false;
  bool _fragileSecured = false;

  /// The receiver signs within the box.
  /// The receiver's signature, drawn in the popup and saved as a PNG.
  String? _drawnSignaturePath;

  final ImagePicker _imagePicker = ImagePicker();
  final List<XFile> _photos = [];
  bool _deliveryOtpVerified = false;
  bool _submitting = false;
  String? _validationMessage;

  /// Signature orders: the receiver's signature photo (no delivery OTP).
  String? get _signaturePath => widget.offerData['signaturePath']?.toString();

  @override
  void initState() {
    super.initState();
    _deliveryOtpVerified = widget.offerData['deliveryOtpVerified'] == true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<TripProvider>().refreshActiveTrip(widget.tripId);
        context.read<TripProvider>().loadDropArrivedAt(widget.tripId);
      }
    });
  }

  Map<String, dynamic> _currentTripData() =>
      context.read<DriverSocketProvider>().dataForTrip(
        widget.tripId,
        context.read<TripProvider>().dataForTrip(
          widget.tripId,
          widget.offerData,
        ),
      );

  Future<ImageSource?> _selectImageSource() =>
      showModalBottomSheet<ImageSource>(
        context: context,
        backgroundColor: colorSurface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (sheetContext) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AppLocalizedText(
                  'Add proof of delivery',
                  style: TextStyle(
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                AppLocalizedText(
                  'delivery_photos_hint'.tr(),
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    color: themed(0xFF9E9E9E),
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.camera_alt_outlined),
                  title: const AppLocalizedText('Camera'),
                  onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.photo_library_outlined),
                  title: const AppLocalizedText('Gallery'),
                  onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
                ),
              ],
            ),
          ),
        ),
      );

  /// The receiver signs in a popup; the saved signature shows on this screen.
  Future<void> _openSignature() async {
    final saved = await showDialog<String>(
      context: context,
      builder: (_) => const _SignatureDialog(),
    );
    if (saved != null && mounted) setState(() => _drawnSignaturePath = saved);
  }

  /// DA-21 step 4: add a delivery photo (up to [maxPhotos]). They are
  /// uploaded together when the delivery is completed.
  Future<void> _addPhoto() async {
    if (_photos.length >= maxPhotos) return;
    final source = await _selectImageSource();
    if (source == null || !mounted) return;
    final image = await pickPhoto(
      context,
      source,
      picker: _imagePicker,
      imageQuality: 75,
      maxWidth: 1600,
    );
    if (image == null || !mounted) return;
    final extension = image.path.split('.').last.toLowerCase();
    if (!{'jpg', 'jpeg', 'png'}.contains(extension)) {
      setState(() {
        _validationMessage = 'Please select a JPG, JPEG, or PNG image.';
      });
      return;
    }
    if (await image.length() > TripProvider.maximumImageBytes) {
      if (!mounted) return;
      setState(() {
        _validationMessage = 'The proof image must be 500KB or smaller.';
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _photos.add(image);
      _validationMessage = null;
    });
  }

  Future<Position> _currentDeliveryPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationServiceDisabledException();
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const PermissionDeniedException('Location permission denied');
    }
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } on TimeoutException {
      final cached = await Geolocator.getLastKnownPosition();
      if (cached != null) return cached;
      rethrow;
    }
  }

  /// DA-21 step 5: upload the ePOD, complete the trip, then collect the
  /// payment (Pay on Delivery) or go to the earnings summary.
  Future<void> _completeDelivery() async {
    final provider = context.read<TripProvider>();
    // Photo proof is optional (up to 4). Scheduled truck jobs and office
    // moves still need the unload checklist.
    final job = TripOfferData(_currentTripData());
    final problem =
        job.needsFullChecklist &&
            !job.hasLoadingHelp &&
            !(_itemsUnloaded && _fragileSecured)
        ? 'delivery_unload_required'
        : null;
    if (problem != null) {
      setState(() => _validationMessage = problem.tr());
      // The message under the form may be off screen: say it here too.
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            key: const ValueKey('delivery-incomplete'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.red.shade700,
            content: AppLocalizedText(problem.tr(), translate: false),
          ),
        );
      return;
    }
    // A signature photo from the receiver step (no delivery OTP), else the
    // one drawn in the box here (sent along with the OTP).
    final receiverSignature = _signaturePath;
    final drawnSignature = receiverSignature == null
        ? _drawnSignaturePath
        : null;
    if (!mounted) return;
    final signature = receiverSignature;
    var deliveryOtp = '';
    if (signature == null) {
      final offer = TripOfferData(_currentTripData());
      deliveryOtp = offer.deliveryOtp.isNotEmpty
          ? offer.deliveryOtp
          : (await provider.savedDeliveryOtp(widget.tripId) ?? '');
      if (!mounted) return;
      if (deliveryOtp.isEmpty) {
        setState(() {
          _validationMessage =
              'Delivery OTP is missing. Verify the receiver OTP again.';
        });
        return;
      }
      // A resumed flow may arrive here without the receiver screen.
      if (!_deliveryOtpVerified) {
        _deliveryOtpVerified = await provider.verifyDeliveryOtp(
          tripId: widget.tripId,
          deliveryOtp: deliveryOtp,
        );
        if (!mounted) return;
        if (!_deliveryOtpVerified) {
          setState(() {
            _validationMessage =
                provider.errorMessage ?? 'Unable to verify delivery OTP.';
          });
          return;
        }
      }
    }

    setState(() => _submitting = true);
    try {
      final position = await _currentDeliveryPosition();
      if (!mounted) return;
      final offer = TripOfferData(_currentTripData());
      final submitted = await provider.submitTripEpod(
        tripId: widget.tripId,
        filePath: _photos.isEmpty ? null : _photos.first.path,
        extraFilePaths: [for (final photo in _photos.skip(1)) photo.path],
        signaturePath: signature ?? drawnSignature,
        deliveryOtp: deliveryOtp,
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyMeters: position.accuracy,
        capturedAt: position.timestamp,
        receiverName: offer.receiverName == '—' ? null : offer.receiverName,
      );
      if (!mounted) return;
      if (!submitted) {
        setState(() => _validationMessage = provider.errorMessage);
        return;
      }
    } on LocationServiceDisabledException {
      if (mounted) {
        setState(() {
          _validationMessage =
              'Enable location services to submit the delivery proof.';
        });
      }
      return;
    } on PermissionDeniedException {
      if (mounted) {
        setState(() {
          _validationMessage =
              'Location permission is required to submit the delivery proof.';
        });
      }
      return;
    } on TimeoutException {
      if (mounted) {
        setState(() {
          _validationMessage =
              'Unable to read your current location. Please try again.';
        });
      }
      return;
    } finally {
      if (mounted) setState(() => _submitting = false);
    }

    final latestData = _currentTripData();
    final success = await provider.completeTrip(widget.tripId);
    if (!mounted) return;
    if (!success) {
      setState(() => _validationMessage = provider.errorMessage);
      return;
    }
    final completedData = <String, dynamic>{
      ...latestData,
      ...provider.epodResult,
      ...provider.completionResult,
      if (deliveryOtp.isNotEmpty) 'deliveryOtp': deliveryOtp,
      'completedAt':
          provider.completionResult['completedAt'] ??
          DateTime.now().toIso8601String(),
    };
    final proofPath = _photos.isEmpty ? null : _photos.first.path;
    final collectPayment = TripOfferData(
      completedData,
    ).needsPostDeliveryPayment;
    // Saved before anything else can interrupt: the Payment screen comes back
    // until the driver taps "Received".
    if (collectPayment) {
      await AppPreferences.setPendingPayment(
        tripId: widget.tripId,
        offerData: completedData,
        proofPath: proofPath,
      );
      if (!mounted) return;
    }
    // DA-23: "Delivered! Rate your trip".
    CustomerNotifiedToast.show(context, CustomerPush.delivered);
    Widget earnings() => DeliveryEarningsScreen(
      tripId: widget.tripId,
      offerData: completedData,
      proofPath: proofPath,
    );
    // DA-21 step 6: Pay on Delivery collects cash / UPI first.
    final next = collectPayment
        ? Builder(
            builder: (context) => PostDeliveryPaymentScreen(
              tripId: widget.tripId,
              offerData: completedData,
              proofPath: proofPath,
              locked: true,
              onReceived: () => Navigator.pushNamedAndRemoveUntil(
                context,
                Routes.driverWallet,
                (_) => false,
              ),
            ),
          )
        : earnings();
    await Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => next),
      (route) => route.isFirst,
    );
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TripProvider>();
    final socket = context.watch<DriverSocketProvider>();
    final offer = TripOfferData(
      socket.dataForTrip(
        widget.tripId,
        provider.dataForTrip(widget.tripId, widget.offerData),
      ),
    );
    final busy = provider.isLoading || _submitting;
    return TripFlowLock(
      tripId: widget.tripId,
      loadId: TripOfferData(widget.offerData).loadId,
      child: Scaffold(
        backgroundColor: colorbackground,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(25, 4, 25, 18),
            children: [
              const TripPageHeader(
                showBack: false,
                title: 'Delivery Verification',
                subtitle: 'Shipment in Progress',
              ),
              const SizedBox(height: 10),
              ReceiverTripCard(
                offer: offer,
                tripId: widget.tripId,
                currentStep: 3,
                showInstructions: false,
              ),
              const SizedBox(height: 12),
              if (offer.mediaUrls.isNotEmpty) ...[
                const SizedBox(height: 12),
                TripMediaGallery(urls: offer.mediaUrls, title: 'Photo Proof'),
              ],
              const SizedBox(height: 16),
              // Unload checklist, unless it had its own screen (DA-21:
              // jobs with loading help) before the receiver step.
              if (!offer.hasLoadingHelp) ...[
                _sectionTitle('delivery_unload_title'.tr()),
                const SizedBox(height: 10),
                LoadingChecklistTile(
                  key: const ValueKey('unload-items'),
                  title: 'delivery_unload_items'.tr(),
                  subtitle: offer.isTwoWheelerJob
                      ? 'checklist_handed_over'.tr()
                      : offer.isTruckJob
                      ? 'delivery_unload_items_sub'.tr()
                      : 'checklist_unloaded_vehicle'.tr(),
                  value: _itemsUnloaded,
                  onChanged: (v) => setState(() => _itemsUnloaded = v),
                ),
                LoadingChecklistTile(
                  key: const ValueKey('unload-fragile'),
                  title: 'delivery_unload_fragile'.tr(),
                  subtitle: offer.isTwoWheelerJob
                      ? 'checklist_handed_undamaged'.tr()
                      : 'delivery_unload_fragile_sub'.tr(),
                  value: _fragileSecured,
                  onChanged: (v) => setState(() => _fragileSecured = v),
                ),
              ],
              const SizedBox(height: 6),
              Builder(
                builder: (_) {
                  final title =
                      (offer.needsFullChecklist
                              ? 'delivery_photos_title_two'
                              : 'delivery_photos_title')
                          .tr();
                  final split = title.indexOf(' (');
                  return Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: split < 0 ? title : title.substring(0, split),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        if (split >= 0) TextSpan(text: title.substring(split)),
                      ],
                    ),
                    style: TextStyle(
                      fontSize: Fonts.sizeBold,
                      color: colorregulartext,
                    ),
                  );
                },
              ),
              const SizedBox(height: 10),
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
                      _photos.length + (_photos.length < maxPhotos ? 1 : 0),
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, index) => index < _photos.length
                      ? _PhotoTile(
                          path: _photos[index].path,
                          onRemove: busy
                              ? null
                              : () => setState(() => _photos.removeAt(index)),
                        )
                      : _AddPhotoTile(
                          key: ValueKey('delivery-photo-add-$index'),
                          enabled: !busy,
                          onTap: _addPhoto,
                        ),
                ),
              ),
              if (_signaturePath != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      Icons.draw_outlined,
                      size: 16,
                      color: colorStatusGreen,
                    ),
                    const SizedBox(width: 6),
                    AppLocalizedText(
                      'delivery_signature_added'.tr(),
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular,
                        color: colorStatusGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
              // Receiver signature, unless signed at the receiver step.
              if (_signaturePath == null) ...[
                const SizedBox(height: 16),
                _sectionTitle('delivery_signature_title'.tr()),
                const SizedBox(height: 10),
                _SignatureTile(
                  path: _drawnSignaturePath,
                  enabled: !busy,
                  onTap: _openSignature,
                ),
              ],
              const SizedBox(height: 16),
              // SOS and ePOD (on delivery), as designed.
              TripSupportActions(
                tripId: widget.tripId,
                tripData: _currentTripData(),
                showProof: true,
              ),
              if (_validationMessage != null) ...[
                const SizedBox(height: 10),
                AppLocalizedText(
                  _validationMessage!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: error,
                    fontSize: Fonts.sizeRegular,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(25, 10, 25, 18),
            child: TripSwipeButton(
              key: const ValueKey('complete-delivery-footer'),
              label: 'Complete Delivery',
              loading: busy,
              onPressed: busy ? null : _completeDelivery,
            ),
          ),
        ),
      ),
    );
  }
}

Widget _sectionTitle(String text) => AppLocalizedText(
  text,
  translate: false,
  style: TextStyle(
    fontSize: Fonts.sizeBold,
    fontWeight: FontWeight.w700,
    color: colorregulartext,
  ),
);

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.path, required this.onRemove});

  final String path;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 75,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.file(File(path), fit: BoxFit.cover),
          Positioned(
            right: 2,
            top: 2,
            child: InkWell(
              onTap: onRemove,
              child: const CircleAvatar(
                radius: 10,
                backgroundColor: Colors.black54,
                child: Icon(Icons.close, size: 13, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// The dashed "Upload Media" tile.
class _AddPhotoTile extends StatelessWidget {
  const _AddPhotoTile({super.key, required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: enabled ? onTap : null,
    borderRadius: BorderRadius.circular(12),
    child: CustomPaint(
      painter: _DashedBorderPainter(themed(0xFFD0D0D0)),
      child: Container(
        width: 75,
        decoration: BoxDecoration(
          color: themed(0xFFF9F9F9),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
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

/// The receiver's signature on the Delivery Verification screen: tap to sign
/// in a popup; once signed it shows the signature (tap to sign again).
class _SignatureTile extends StatelessWidget {
  const _SignatureTile({
    required this.path,
    required this.enabled,
    required this.onTap,
  });

  final String? path;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    key: const ValueKey('signature-tile'),
    onTap: enabled ? onTap : null,
    borderRadius: BorderRadius.circular(12),
    child: Container(
      height: 150,
      width: double.infinity,
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorDashedBorder),
      ),
      child: path == null
          ? Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.draw_outlined, color: colorRegularSubText, size: 26),
                const SizedBox(height: 6),
                AppLocalizedText(
                  'delivery_sign_tap'.tr(),
                  translate: false,
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    color: colorRegularSubText,
                  ),
                ),
              ],
            )
          : Stack(
              children: [
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Image.file(
                      File(path!),
                      key: const ValueKey('signature-preview'),
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                Positioned(
                  right: 10,
                  top: 6,
                  child: AppLocalizedText(
                    'delivery_sign_change'.tr(),
                    translate: false,
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular,
                      color: colorsecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
    ),
  );
}

/// The signing popup: draw, Clear, Cancel or Save. Pops the saved PNG's path.
class _SignatureDialog extends StatefulWidget {
  const _SignatureDialog();

  @override
  State<_SignatureDialog> createState() => _SignatureDialogState();
}

class _SignatureDialogState extends State<_SignatureDialog> {
  final _controller = SignaturePadController();
  bool _saving = false;
  bool _empty = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_controller.isEmpty) {
      setState(() => _empty = true);
      return;
    }
    setState(() => _saving = true);
    final path = await _controller.saveAsPng();
    if (!mounted) return;
    if (path == null) {
      setState(() {
        _saving = false;
        _empty = true;
      });
      return;
    }
    Navigator.pop(context, path);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const ValueKey('signature-dialog'),
    backgroundColor: colorSurface,
    insetPadding: const EdgeInsets.symmetric(horizontal: 20),
    title: AppLocalizedText('delivery_signature_title'.tr(), translate: false),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SignaturePad(controller: _controller, height: 200),
        if (_empty) ...[
          const SizedBox(height: 8),
          AppLocalizedText(
            'delivery_sign_required'.tr(),
            translate: false,
            style: TextStyle(color: error, fontSize: Fonts.sizeRegular),
          ),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: AppLocalizedText('cancel'.tr(), translate: false),
      ),
      FilledButton(
        key: const ValueKey('signature-save'),
        onPressed: _saving ? null : _save,
        style: FilledButton.styleFrom(
          backgroundColor: colorsecondary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        ),
        child: AppLocalizedText('settings_done'.tr(), translate: false),
      ),
    ],
  );
}
