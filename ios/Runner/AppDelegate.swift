import Flutter
import GoogleMaps
import UIKit
import UserNotifications
import Vision

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
      // Lets local notifications (new requests) show while the app is open.
      UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
      GMSServices.provideAPIKey("AIzaSyAyEh9_UR5oRxGSU5bwZ7YU9fsa25TLito")
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    FlutterMethodChannel(
      name: "movezo/face_check",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setMethodCallHandler { call, result in
      guard call.method == "countFaces",
        let arguments = call.arguments as? [String: Any],
        let path = arguments["path"] as? String
      else {
        result(FlutterMethodNotImplemented)
        return
      }
      AppDelegate.countFaces(path: path, result: result)
    }
  }

  /// Faces large enough to be the photo's subject (see FaceCheck in Dart).
  private static func countFaces(path: String, result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async {
      let request = VNDetectFaceRectanglesRequest()
      let handler = VNImageRequestHandler(url: URL(fileURLWithPath: path), options: [:])
      do {
        try handler.perform([request])
        let faces = request.results ?? []
        let count = faces.filter { $0.boundingBox.width >= 0.15 }.count
        DispatchQueue.main.async { result(count) }
      } catch {
        DispatchQueue.main.async {
          result(
            FlutterError(
              code: "face_check", message: error.localizedDescription, details: nil))
        }
      }
    }
  }
}
