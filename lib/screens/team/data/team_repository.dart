import '../models/team_member.dart';

/// Team data source. [SampleTeamRepository] holds sample data until the
/// backend contract for team members is defined; swap in an API
/// implementation in `TeamProvider` when it is.
abstract class TeamRepository {
  Future<List<TeamMember>> members();

  /// Invites a member; the repository assigns the id.
  Future<TeamMember> invite({
    required String name,
    required String phone,
    required TeamMemberRole role,
  });
  Future<void> remove(String id);
}

/// In-memory sample team. NOT real data.
class SampleTeamRepository implements TeamRepository {
  SampleTeamRepository();

  final List<TeamMember> _items = [
    const TeamMember(
      id: 'sample-1',
      name: 'Rohit Chandnani',
      phone: '9866937834',
      role: TeamMemberRole.driver,
      status: TeamMemberStatus.active,
    ),
    const TeamMember(
      id: 'sample-2',
      name: 'Kunal Mehta',
      phone: '9876543210',
      role: TeamMemberRole.loader,
      status: TeamMemberStatus.active,
    ),
    const TeamMember(
      id: 'sample-3',
      name: 'Priya Shah',
      phone: '9898989898',
      role: TeamMemberRole.loader,
    ),
  ];
  var _nextId = 0;

  @override
  Future<List<TeamMember>> members() async => List.of(_items);

  @override
  Future<TeamMember> invite({
    required String name,
    required String phone,
    required TeamMemberRole role,
  }) async {
    final member = TeamMember(
      id: 'sample-new-${_nextId++}',
      name: name,
      phone: phone,
      role: role,
    );
    _items.add(member);
    return member;
  }

  @override
  Future<void> remove(String id) async => _items.removeWhere((m) => m.id == id);
}
