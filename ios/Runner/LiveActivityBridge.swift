import ActivityKit
import Flutter
import Foundation

/// Starts, updates and ends the trip Live Activity for the Dart side
/// (`movezo/live_activity`). Does nothing before iOS 16.2.
enum LiveActivityBridge {
  static func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard #available(iOS 16.2, *) else {
      result(false)
      return
    }
    let arguments = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "areEnabled":
      result(ActivityAuthorizationInfo().areActivitiesEnabled)
    case "upsert":
      Task {
        result(await upsert(arguments))
      }
    case "end":
      Task {
        await endAll()
        result(true)
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  @available(iOS 16.2, *)
  private static func upsert(_ values: [String: Any]) async -> Bool {
    guard ActivityAuthorizationInfo().areActivitiesEnabled,
      let tripId = values["tripId"] as? String
    else { return false }
    let state = MoveZoTripAttributes.ContentState(
      headline: values["headline"] as? String ?? "",
      subtitle: values["subtitle"] as? String ?? "",
      etaMinutes: values["etaMinutes"] as? Int,
      progress: values["progress"] as? Double ?? 0)
    let content = ActivityContent(state: state, staleDate: nil)
    // Another trip's card is replaced.
    for activity in Activity<MoveZoTripAttributes>.activities
    where activity.attributes.tripId != tripId {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
    if let current = Activity<MoveZoTripAttributes>.activities.first(where: {
      $0.attributes.tripId == tripId
    }) {
      await current.update(content)
      return true
    }
    do {
      _ = try Activity.request(
        attributes: MoveZoTripAttributes(
          tripId: tripId,
          pickup: values["pickup"] as? String ?? "",
          drop: values["drop"] as? String ?? ""),
        content: content,
        pushType: nil)
      return true
    } catch {
      return false
    }
  }

  @available(iOS 16.2, *)
  private static func endAll() async {
    for activity in Activity<MoveZoTripAttributes>.activities {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
  }
}
