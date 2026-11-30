import 'package:flutter/services.dart';

/// What a profile photo shows. [unchecked]: this phone could not look, so the
/// photo is not held back.
enum FaceCheckResult { oneFace, noFace, severalFaces, unchecked }

/// A partner's profile photo must show their face. The phone's own detector
/// (ML Kit on Android, Vision on iOS) counts the faces large enough to be the
/// subject; nothing leaves the phone.
abstract final class FaceCheck {
  static const channel = MethodChannel('movezo/face_check');

  static Future<FaceCheckResult> check(String path) async {
    try {
      final faces = await channel
          .invokeMethod<int>('countFaces', {'path': path})
          .timeout(const Duration(seconds: 15));
      return switch (faces) {
        null => FaceCheckResult.unchecked,
        0 => FaceCheckResult.noFace,
        1 => FaceCheckResult.oneFace,
        _ => FaceCheckResult.severalFaces,
      };
    } catch (_) {
      return FaceCheckResult.unchecked;
    }
  }
}
