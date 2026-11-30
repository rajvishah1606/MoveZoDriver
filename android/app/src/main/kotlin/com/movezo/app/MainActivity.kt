package com.movezo.partner

import android.net.Uri
import android.os.Build
import android.view.WindowManager
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.face.FaceDetection
import com.google.mlkit.vision.face.FaceDetectorOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Shown over the lock screen only while a new request popup is open
        // (LockScreenRequest in Dart), never for the rest of the app.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "movezo/lock_screen")
            .setMethodCallHandler { call, result ->
                if (call.method != "showOverLockScreen") {
                    result.notImplemented()
                } else {
                    val on = call.argument<Boolean>("on") == true
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                        setShowWhenLocked(on)
                        setTurnScreenOn(on)
                    } else {
                        @Suppress("DEPRECATION")
                        val flags = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                            WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
                        if (on) window.addFlags(flags) else window.clearFlags(flags)
                    }
                    result.success(null)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "movezo/face_check")
            .setMethodCallHandler { call, result ->
                val path = call.argument<String>("path")
                if (call.method != "countFaces" || path == null) {
                    result.notImplemented()
                } else {
                    countFaces(path, result)
                }
            }
    }

    /** Faces large enough to be the photo's subject (see FaceCheck in Dart). */
    private fun countFaces(path: String, result: MethodChannel.Result) {
        try {
            val image = InputImage.fromFilePath(this, Uri.fromFile(File(path)))
            val detector = FaceDetection.getClient(
                FaceDetectorOptions.Builder()
                    .setPerformanceMode(FaceDetectorOptions.PERFORMANCE_MODE_ACCURATE)
                    .setMinFaceSize(MIN_FACE_SHARE)
                    .build()
            )
            detector.process(image)
                .addOnSuccessListener { faces ->
                    val smallest = MIN_FACE_SHARE * minOf(image.width, image.height)
                    result.success(faces.count { it.boundingBox.width() >= smallest })
                }
                .addOnFailureListener { result.error("face_check", it.message, null) }
                .addOnCompleteListener { detector.close() }
        } catch (error: Exception) {
            result.error("face_check", error.message, null)
        }
    }

    private companion object {
        /** A face's width as a share of the photo's shorter side. */
        const val MIN_FACE_SHARE = 0.15f
    }
}
