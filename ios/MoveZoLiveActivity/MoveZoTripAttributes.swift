import ActivityKit
import Foundation

/// What the trip Live Activity shows. Shared by the app (which starts and
/// updates it) and the widget extension (which draws it).
@available(iOS 16.1, *)
struct MoveZoTripAttributes: ActivityAttributes {
  struct ContentState: Codable, Hashable {
    /// The big line, e.g. "Arriving in 5 mins".
    var headline: String
    /// The small line above it, e.g. "Heading to pickup".
    var subtitle: String
    var etaMinutes: Int?
    /// 0...1 along the bar.
    var progress: Double
  }

  var tripId: String
  var pickup: String
  var drop: String
}
