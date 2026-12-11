import CoreLocation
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
      // iOS relaunches a closed app for a location change: listen again.
      ClosedAppLocation.shared.resume()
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
    FlutterMethodChannel(
      name: "movezo/background_location",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setMethodCallHandler { call, result in
      ClosedAppLocation.shared.handle(call, result: result)
    }
    FlutterMethodChannel(
      name: "movezo/live_activity",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setMethodCallHandler { call, result in
      LiveActivityBridge.handle(call, result: result)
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

/// Sends the driver's location while the app is closed or force-quit, as long
/// as they are online. iOS only wakes a closed app when the phone has moved a
/// significant distance (about 500 m) and location access is "Always".
/// While the app is open it stays quiet: Flutter does the sending.
final class ClosedAppLocation: NSObject, CLLocationManagerDelegate {
  static let shared = ClosedAppLocation()

  private var manager: CLLocationManager?
  private var lastAttempt = Date.distantPast
  private let store = UserDefaults.standard

  private enum Key {
    static let driverUrl = "closed_location_driver_url"
    static let tripUrl = "closed_location_trip_url"
    // Written by Flutter's shared_preferences.
    static let online = "flutter.driver_is_online"
    static let token = "flutter.access_token"
    static let vehicle = "flutter.driver_online_vehicle_id"
    static let trip = "flutter.tracked_trip_id"
    static let appSentAt = "flutter.location_sent_at"
    static let appTripSentAt = "flutter.trip_location_sent_at"
  }

  func handle(_ call: FlutterMethodCall, result: FlutterResult) {
    switch call.method {
    case "start":
      let arguments = call.arguments as? [String: Any]
      store.set(arguments?["driverUrl"], forKey: Key.driverUrl)
      store.set(arguments?["tripUrl"], forKey: Key.tripUrl)
      listen()
      // Without "Always", iOS will not wake a closed app.
      manager?.requestAlwaysAuthorization()
      result(nil)
    case "stop":
      stop()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func resume() {
    if store.string(forKey: Key.driverUrl) != nil { listen() }
  }

  private func listen() {
    if manager == nil {
      let manager = CLLocationManager()
      manager.delegate = self
      manager.desiredAccuracy = kCLLocationAccuracyBest
      manager.distanceFilter = 10
      manager.pausesLocationUpdatesAutomatically = false
      manager.allowsBackgroundLocationUpdates = true
      self.manager = manager
    }
    manager?.startMonitoringSignificantLocationChanges()
  }

  private func stop() {
    store.removeObject(forKey: Key.driverUrl)
    store.removeObject(forKey: Key.tripUrl)
    manager?.stopMonitoringSignificantLocationChanges()
    manager?.stopUpdatingLocation()
    manager = nil
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let location = locations.last else { return }
    guard store.bool(forKey: Key.online),
      let token = store.string(forKey: Key.token), !token.isEmpty
    else {
      stop()
      return
    }
    let trip = store.string(forKey: Key.trip)
    // The open app is sending these itself.
    let sendDriver = quiet(Key.appSentAt, seconds: 75)
    let sendTrip = trip != nil && quiet(Key.appTripSentAt, seconds: 30)
    guard sendDriver || sendTrip else { return }
    // Woken after being closed: ask for continuous updates while iOS allows.
    manager.startUpdatingLocation()
    guard Date().timeIntervalSince(lastAttempt) >= 15 else { return }
    lastAttempt = Date()

    let heading = location.course >= 0 && location.course < 360 ? location.course : 0
    if let url = store.string(forKey: Key.driverUrl) {
      var body: [String: Any] = [
        "lat": location.coordinate.latitude,
        "lng": location.coordinate.longitude,
        "heading": heading,
        "isOnline": true,
      ]
      if let vehicle = store.string(forKey: Key.vehicle) {
        body["vehicleId"] = Int(vehicle) ?? vehicle as Any
      }
      sendDriverLocation(url, token: token, body: body)
    }
    if let trip = trip, let template = store.string(forKey: Key.tripUrl) {
      var body: [String: Any] = [
        "latitude": location.coordinate.latitude,
        "longitude": location.coordinate.longitude,
        "heading": heading,
        "speedKph": location.speed > 0 ? location.speed * 3.6 : 0,
      ]
      if location.horizontalAccuracy > 0 {
        body["accuracyMeters"] = location.horizontalAccuracy
      }
      post(template.replacingOccurrences(of: "TRIP_ID", with: trip), token: token, body: body) {
        status, _ in
        if status == 401 { self.stop() }
        // The trip finished or was cancelled meanwhile.
        if [404, 409, 410].contains(status) { self.store.removeObject(forKey: Key.trip) }
      }
    }
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

  private func sendDriverLocation(_ url: String, token: String, body: [String: Any]) {
    post(url, token: token, body: body) { status, data in
      // Signed out, or the server took the driver offline.
      let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
      let offline = (json?["data"] as? [String: Any])?["isOnline"] as? Bool == false
      if offline {
        self.store.set(false, forKey: Key.online)
        self.store.removeObject(forKey: Key.vehicle)
      }
      if status == 401 || offline { self.stop() }
    }
  }

  private func quiet(_ key: String, seconds: Double) -> Bool {
    let sentAt = store.double(forKey: key) / 1000
    return Date().timeIntervalSince1970 - sentAt > seconds
  }

  private func post(
    _ url: String, token: String, body: [String: Any],
    done: @escaping (Int, Data?) -> Void
  ) {
    guard let url = URL(string: url),
      let data = try? JSONSerialization.data(withJSONObject: body)
    else { return }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.httpBody = data
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    // Time to finish the request before iOS suspends the app again.
    var task = UIBackgroundTaskIdentifier.invalid
    let end = {
      UIApplication.shared.endBackgroundTask(task)
      task = .invalid
    }
    task = UIApplication.shared.beginBackgroundTask(expirationHandler: end)
    URLSession.shared.dataTask(with: request) { data, response, _ in
      DispatchQueue.main.async {
        done((response as? HTTPURLResponse)?.statusCode ?? 0, data)
        end()
      }
    }.resume()
  }
}
