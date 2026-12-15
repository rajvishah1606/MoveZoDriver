package com.movezo.partner

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.WindowManager
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.face.FaceDetection
import com.google.mlkit.vision.face.FaceDetectorOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val handler = Handler(Looper.getMainLooper())
    private val hideOverLockScreen = Runnable { showOverLockScreen(false) }

    override fun onCreate(savedInstanceState: Bundle?) {
        if (isNotificationLaunch(intent)) showForOffer()
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        if (isNotificationLaunch(intent)) showForOffer()
        super.onNewIntent(intent)
    }

    override fun onDestroy() {
        handler.removeCallbacks(hideOverLockScreen)
        super.onDestroy()
    }

    // A new request's full-screen notification launches this activity. Without
    // these flags Android starts it behind a dark, locked screen. They are not
    // cleared in onStop: waking the screen stops the activity once more, and
    // clearing then puts the lock screen back over the request.
    private fun isNotificationLaunch(intent: Intent?) =
        intent?.action == "SELECT_NOTIFICATION"

    // Over the lock screen only long enough to answer the request.
    private fun showForOffer() {
        showOverLockScreen(true)
        handler.removeCallbacks(hideOverLockScreen)
        handler.postDelayed(hideOverLockScreen, OVER_LOCK_SCREEN_MS)
    }

    private fun showOverLockScreen(show: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(show)
            setTurnScreenOn(show)
        } else {
            @Suppress("DEPRECATION")
            val flags = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            if (show) window.addFlags(flags) else window.clearFlags(flags)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "movezo/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "sdkInt" -> result.success(Build.VERSION.SDK_INT)
                    "manufacturer" -> result.success(Build.MANUFACTURER)
                    else -> result.notImplemented()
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

        /** Longer than any request window (10 s first ring, 60 s later). */
        const val OVER_LOCK_SCREEN_MS = 120_000L
    }
}
