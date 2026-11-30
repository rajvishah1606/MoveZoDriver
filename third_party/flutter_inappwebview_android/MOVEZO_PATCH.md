# Local compatibility patch

Source: flutter_inappwebview_android 1.1.3 from pub.dev, Apache-2.0.
The upstream LICENSE is retained alongside the unchanged lib/android sources.

Only `android/build.gradle` differs: both default ProGuard files use
`proguard-android-optimize.txt` instead of `proguard-android.txt`. Android Gradle
Plugin 9 rejects the latter at project evaluation. No WebView logic or plugin
version is changed. Remove this override when a stable upstream release supports
AGP 9. Do not patch the global pub cache.
