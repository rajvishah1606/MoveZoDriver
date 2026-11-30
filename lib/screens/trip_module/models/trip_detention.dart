/// A trip's waiting (detention) clock, as saved by the server
/// (driver-trip-waiting-time-frontend.html).
///
/// The server's `startedAt` / `stoppedAt` / `durationSeconds` are the source of
/// truth. This is a recorded timer only: the customer's waiting charge is
/// computed separately by the backend from the trip's arrival timestamps.
class TripDetention {
  const TripDetention({
    required this.tripId,
    required this.status,
    this.id,
    this.reason,
    this.startedAt,
    this.stoppedAt,
    this.durationSeconds,
  });

  final String tripId;
  final String? id;

  /// `active` or `stopped`.
  final String status;
  final String? reason;
  final DateTime? startedAt;
  final DateTime? stoppedAt;
  final int? durationSeconds;

  bool get isActive => status.toLowerCase() == 'active';

  /// Elapsed waiting: the server duration once stopped, else counted from the
  /// server's start time. Null when the start time is unknown (e.g. a 409
  /// "already active" after the local record was lost).
  Duration? elapsed([DateTime? now]) {
    if (!isActive) {
      if (durationSeconds != null) return Duration(seconds: durationSeconds!);
      if (startedAt != null && stoppedAt != null) {
        return stoppedAt!.difference(startedAt!);
      }
      return null;
    }
    final start = startedAt;
    if (start == null) return null;
    final value = (now ?? DateTime.now()).difference(start);
    return value.isNegative ? Duration.zero : value;
  }

  factory TripDetention.fromJson(String tripId, Map<String, dynamic> json) {
    DateTime? date(dynamic value) =>
        DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    String? text(dynamic value) {
      final result = value?.toString().trim() ?? '';
      return result.isEmpty ? null : result;
    }

    return TripDetention(
      tripId: text(json['tripId']) ?? tripId,
      id: text(json['id']),
      status: text(json['status']) ?? 'active',
      reason: text(json['reason']),
      startedAt: date(json['startedAt']),
      stoppedAt: date(json['stoppedAt']),
      durationSeconds: int.tryParse(json['durationSeconds']?.toString() ?? ''),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'tripId': tripId,
    'status': status,
    'reason': reason,
    'startedAt': startedAt?.toUtc().toIso8601String(),
    'stoppedAt': stoppedAt?.toUtc().toIso8601String(),
    'durationSeconds': durationSeconds,
  };

  /// "04:12" / "1:05:30".
  static String format(Duration value) {
    String two(int n) => n.toString().padLeft(2, '0');
    final seconds = value.inSeconds;
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    return hours > 0
        ? '$hours:${two(minutes)}:${two(seconds % 60)}'
        : '${two(minutes)}:${two(seconds % 60)}';
  }
}
