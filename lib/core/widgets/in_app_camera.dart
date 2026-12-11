import 'dart:io';

import 'package:camera/camera.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'app_localized_text.dart';

/// Picks a photo: the camera inside the app, the gallery with the system
/// picker.
///
/// The phone's own camera app sends this app to the background, where a
/// phone short of memory closes it (it then restarts and the photo is
/// lost). The in-app camera keeps the app in front.
Future<XFile?> pickPhoto(
  BuildContext context,
  ImageSource source, {
  double? maxWidth,
  double? maxHeight,
  int? imageQuality,
  ImagePicker? picker,
}) {
  if (source == ImageSource.camera) return InAppCameraScreen.capture(context);
  return (picker ?? ImagePicker()).pickImage(
    source: source,
    maxWidth: maxWidth,
    maxHeight: maxHeight,
    imageQuality: imageQuality,
  );
}

/// Full-screen camera: take a photo, then Retake or Use photo.
class InAppCameraScreen extends StatefulWidget {
  const InAppCameraScreen({super.key});

  /// The photo taken, or null when closed.
  static Future<XFile?> capture(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).push<XFile>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => const InAppCameraScreen(),
        ),
      );

  @override
  State<InAppCameraScreen> createState() => _InAppCameraScreenState();
}

class _InAppCameraScreenState extends State<InAppCameraScreen>
    with WidgetsBindingObserver {
  List<CameraDescription> _cameras = const [];
  CameraController? _controller;
  int _cameraIndex = 0;
  FlashMode _flash = FlashMode.off;
  XFile? _photo;
  bool _taking = false;

  /// Why the camera can't be used (no camera, permission denied…).
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  // The camera is released while the app is in the background and opened
  // again on return.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (state == AppLifecycleState.inactive) {
      if (controller == null || !controller.value.isInitialized) return;
      _controller = null;
      controller.dispose();
    } else if (state == AppLifecycleState.resumed && _photo == null) {
      _open();
    }
  }

  Future<void> _start() async {
    try {
      _cameras = await availableCameras().timeout(const Duration(seconds: 5));
    } catch (_) {
      _cameras = const [];
    }
    if (!mounted) return;
    if (_cameras.isEmpty) {
      setState(() => _error = 'camera_unavailable');
      return;
    }
    // The back camera first.
    final back = _cameras.indexWhere(
      (camera) => camera.lensDirection == CameraLensDirection.back,
    );
    _cameraIndex = back < 0 ? 0 : back;
    await _open();
  }

  Future<void> _open({bool retry = true}) async {
    if (_cameras.isEmpty) return;
    final previous = _controller;
    _controller = null;
    await previous?.dispose();
    // 720p: sharp enough for documents, small enough for upload limits.
    final controller = CameraController(
      _cameras[_cameraIndex],
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );
    try {
      await controller.initialize();
      await controller.setFlashMode(_flash);
    } catch (error) {
      await controller.dispose();
      if (!mounted) return;
      // The first open can fail while the permission prompt is on screen;
      // one more try after a moment usually works.
      if (retry &&
          !(error is CameraException && error.code.contains('AccessDenied'))) {
        await Future<void>.delayed(const Duration(milliseconds: 600));
        if (mounted && _controller == null) return _open(retry: false);
        return;
      }
      setState(
        () => _error =
            error is CameraException && error.code.contains('AccessDenied')
            ? 'camera_permission_denied'
            : 'camera_unavailable',
      );
      return;
    }
    if (!mounted) {
      await controller.dispose();
      return;
    }
    setState(() {
      _controller = controller;
      _error = null;
    });
  }

  Future<void> _take() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _taking) {
      return;
    }
    setState(() => _taking = true);
    try {
      final photo = await controller.takePicture();
      if (mounted) setState(() => _photo = photo);
    } on CameraException {
      if (mounted) setState(() => _error = 'camera_unavailable');
    } finally {
      if (mounted) setState(() => _taking = false);
    }
  }

  Future<void> _flip() async {
    if (_cameras.length < 2) return;
    _cameraIndex = (_cameraIndex + 1) % _cameras.length;
    await _open();
  }

  Future<void> _toggleFlash() async {
    final next = switch (_flash) {
      FlashMode.off => FlashMode.auto,
      FlashMode.auto => FlashMode.always,
      _ => FlashMode.off,
    };
    try {
      await _controller?.setFlashMode(next);
      if (mounted) setState(() => _flash = next);
    } on CameraException {
      // No flash on this camera.
    }
  }

  /// The phone's camera app, when the in-app camera can't be used.
  Future<void> _usePhoneCamera() async {
    final photo = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 1600,
      imageQuality: 75,
    );
    if (mounted) Navigator.pop(context, photo);
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final photo = _photo;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: Row(
                children: [
                  IconButton(
                    key: const ValueKey('camera-close'),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                  const Spacer(),
                  if (photo == null && controller != null)
                    IconButton(
                      onPressed: _toggleFlash,
                      icon: Icon(switch (_flash) {
                        FlashMode.auto => Icons.flash_auto_rounded,
                        FlashMode.always => Icons.flash_on_rounded,
                        _ => Icons.flash_off_rounded,
                      }, color: Colors.white),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: photo != null
                    ? Image.file(File(photo.path), fit: BoxFit.contain)
                    : _error != null
                    ? _CameraError(
                        message: _error!,
                        onUsePhoneCamera: _usePhoneCamera,
                      )
                    : controller == null || !controller.value.isInitialized
                    ? const CircularProgressIndicator(color: Colors.white)
                    : CameraPreview(controller),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
              child: photo != null
                  ? Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const ValueKey('camera-retake'),
                            onPressed: () {
                              setState(() => _photo = null);
                              if (_controller == null) _open();
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white54),
                              minimumSize: const Size.fromHeight(48),
                            ),
                            icon: const Icon(Icons.refresh_rounded),
                            label: AppLocalizedText('camera_retake'.tr()),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton.icon(
                            key: const ValueKey('camera-use'),
                            onPressed: () => Navigator.pop(context, photo),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF1648FF),
                              minimumSize: const Size.fromHeight(48),
                            ),
                            icon: const Icon(Icons.check_rounded),
                            label: AppLocalizedText('camera_use_photo'.tr()),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        const SizedBox(width: 48),
                        // Shutter.
                        GestureDetector(
                          key: const ValueKey('camera-shutter'),
                          onTap: controller == null ? null : _take,
                          child: Container(
                            width: 74,
                            height: 74,
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 4),
                            ),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _taking ? Colors.white54 : Colors.white,
                              ),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 48,
                          child: _cameras.length < 2 || controller == null
                              ? null
                              : IconButton(
                                  onPressed: _flip,
                                  icon: const Icon(
                                    Icons.cameraswitch_rounded,
                                    color: Colors.white,
                                  ),
                                ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CameraError extends StatelessWidget {
  const _CameraError({required this.message, required this.onUsePhoneCamera});
  final String message;
  final VoidCallback onUsePhoneCamera;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(28),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.no_photography_outlined,
          color: Colors.white70,
          size: 48,
        ),
        const SizedBox(height: 12),
        AppLocalizedText(
          message.tr(),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, height: 1.4),
        ),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: onUsePhoneCamera,
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            side: const BorderSide(color: Colors.white54),
          ),
          child: AppLocalizedText('camera_use_phone_camera'.tr()),
        ),
      ],
    ),
  );
}
