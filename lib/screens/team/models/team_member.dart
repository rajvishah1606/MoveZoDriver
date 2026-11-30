enum TeamMemberRole { driver, loader }

enum TeamMemberStatus { active, invited }

/// A person on the driver's team (a second driver or a loader).
class TeamMember {
  const TeamMember({
    required this.id,
    required this.name,
    required this.phone,
    required this.role,
    this.status = TeamMemberStatus.invited,
  });

  final String id;
  final String name;

  /// 10-digit mobile number, without the country code.
  final String phone;
  final TeamMemberRole role;
  final TeamMemberStatus status;

  /// First letters of the first two words, for the avatar.
  String get initials {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return words.take(2).map((w) => w[0].toUpperCase()).join();
  }
}
