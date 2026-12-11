import ActivityKit
import SwiftUI
import WidgetKit

private let brand = Color(red: 0x16 / 255, green: 0x48 / 255, blue: 0xFF / 255)

@main
struct MoveZoWidgets: WidgetBundle {
  var body: some Widget {
    MoveZoTripLiveActivity()
  }
}

struct MoveZoTripLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: MoveZoTripAttributes.self) { context in
      LockScreenCard(context: context)
        .activityBackgroundTint(.white)
        .activitySystemActionForegroundColor(brand)
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          Image("MoveZoLogo")
            .resizable()
            .frame(width: 34, height: 34)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        DynamicIslandExpandedRegion(.trailing) {
          if let eta = context.state.etaMinutes {
            Text("\(eta) min")
              .font(.system(size: 15, weight: .bold))
              .foregroundColor(.white)
          }
        }
        DynamicIslandExpandedRegion(.center) {
          VStack(alignment: .leading, spacing: 2) {
            Text(context.state.subtitle)
              .font(.system(size: 13))
              .foregroundColor(.white.opacity(0.7))
            Text(context.state.headline)
              .font(.system(size: 20, weight: .heavy))
              .foregroundColor(.white)
              .minimumScaleFactor(0.7)
              .lineLimit(1)
          }
        }
        DynamicIslandExpandedRegion(.bottom) {
          TripProgressBar(progress: context.state.progress, track: .white.opacity(0.25))
            .padding(.top, 4)
        }
      } compactLeading: {
        Image("MoveZoLogo")
          .resizable()
          .frame(width: 22, height: 22)
          .clipShape(RoundedRectangle(cornerRadius: 6))
      } compactTrailing: {
        if let eta = context.state.etaMinutes {
          Text("\(eta)m")
            .font(.system(size: 14, weight: .bold))
            .foregroundColor(.white)
        }
      } minimal: {
        Image("MoveZoLogo")
          .resizable()
          .frame(width: 22, height: 22)
          .clipShape(RoundedRectangle(cornerRadius: 6))
      }
      .keylineTint(brand)
    }
  }
}

/// The lock-screen card: logo and name, a small line, the big headline, the
/// route bar with the M marker, and the partner on the right.
private struct LockScreenCard: View {
  let context: ActivityViewContext<MoveZoTripAttributes>

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 6) {
          Image("MoveZoLogo")
            .resizable()
            .frame(width: 24, height: 24)
            .clipShape(RoundedRectangle(cornerRadius: 6))
          Text("MoveZo Partner")
            .font(.system(size: 15, weight: .heavy))
            .foregroundColor(brand)
        }
        .padding(.bottom, 6)
        Text(context.state.subtitle)
          .font(.system(size: 14))
          .foregroundColor(.black.opacity(0.65))
        Text(context.state.headline)
          .font(.system(size: 26, weight: .heavy))
          .foregroundColor(.black)
          .minimumScaleFactor(0.7)
          .lineLimit(1)
        TripProgressBar(progress: context.state.progress, track: .black.opacity(0.1))
          .padding(.top, 6)
      }
      Image("MoveZoPartner")
        .resizable()
        .scaledToFit()
        .frame(width: 76, height: 76)
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }
    .padding(16)
  }
}

/// A rounded track, filled in blue up to the M marker.
private struct TripProgressBar: View {
  let progress: Double
  let track: Color

  var body: some View {
    GeometryReader { box in
      let marker: CGFloat = 22
      let travel = max(box.size.width - marker, 0)
      let x = travel * CGFloat(min(max(progress, 0), 1))
      ZStack(alignment: .leading) {
        Capsule().fill(track).frame(height: 8)
        Capsule().fill(brand).frame(width: x + marker / 2, height: 8)
        Image("MoveZoLogo")
          .resizable()
          .frame(width: marker, height: marker)
          .clipShape(RoundedRectangle(cornerRadius: 6))
          .offset(x: x)
      }
      .frame(maxHeight: .infinity)
    }
    .frame(height: 24)
  }
}
