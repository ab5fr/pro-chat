import 'peer_connection_manager.dart';

class MeshCoordinator {
  MeshCoordinator(this._peerManager);

  final PeerConnectionManager _peerManager;
  final Map<String, Set<String>> _groupMembers = {};

  void registerGroup(String groupId, List<String> members) {
    _groupMembers[groupId] = members.toSet();
  }

  List<String> groupMembers(String groupId) {
    return _groupMembers[groupId]?.toList() ?? [];
  }

  Future<void> ensureMesh({
    required String groupId,
    required String localUsername,
    required List<String> members,
  }) async {
    registerGroup(groupId, members);
    for (final member in members) {
      if (member == localUsername) continue;
      if (!_peerManager.isPeerConnected(member)) {
        await _peerManager.connectToPeer(member, groupId: groupId);
      }
    }
  }

  Future<void> connectAllMembers({
    required String localUsername,
    required List<String> members,
    String? groupId,
  }) async {
    for (final member in members) {
      if (member == localUsername) continue;
      if (!_peerManager.isPeerConnected(member)) {
        await _peerManager.connectToPeer(member, groupId: groupId);
      }
    }
  }
}
