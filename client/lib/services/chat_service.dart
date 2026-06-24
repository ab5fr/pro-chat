import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../crypto/crypto_service.dart';
import '../models/models.dart';
import '../models/protocol_types.dart';
import '../p2p/mesh_coordinator.dart';
import '../p2p/peer_connection_manager.dart';
import '../signaling/signaling_client.dart';
import '../storage/message_database.dart';

class ChatService extends ChangeNotifier {
  ChatService()
      : _crypto = CryptoService(const FlutterSecureStorage()),
        _signaling = SignalingClient(),
        _uuid = const Uuid();

  final CryptoService _crypto;
  final SignalingClient _signaling;
  final Uuid _uuid;

  MessageDatabase? _db;
  PeerConnectionManager? _peerManager;
  MeshCoordinator? _mesh;

  StreamSubscription<SignalingEnvelope>? _signalingSub;

  String? _serverUrl;
  String? _username;
  final Map<String, Contact> _contacts = {};
  final Map<String, List<ChatMessage>> _messagesByChat = {};
  final Map<String, ChatThread> _chats = {};
  final Map<String, String> _remoteIdentityKeys = {};
  final Set<String> _connectedPeers = {};

  String? get username => _username;
  String? get serverUrl => _serverUrl;
  bool get isConnected => _signaling.isConnected;
  List<ChatThread> get chats => _chats.values.toList()
    ..sort((a, b) => a.title.compareTo(b.title));

  List<ChatMessage> messagesFor(String chatId) =>
      List.unmodifiable(_messagesByChat[chatId] ?? []);

  Contact? contactFor(String name) => _contacts[name];

  Set<String> get connectedPeers => Set.unmodifiable(_connectedPeers);

  Future<void> connect({
    required String serverUrl,
    required String username,
  }) async {
    _serverUrl = serverUrl;
    _username = username;

    await _crypto.loadOrCreateIdentity(username);

    final dir = await getApplicationDocumentsDirectory();
    _db = await MessageDatabase.open(p.join(dir.path, 'users', username));
    await _loadChatsFromDb();

    await _signaling.connect(
      serverUrl: serverUrl,
      username: username,
      identityKeyBase64: _crypto.identityKeyBase64,
    );

    _peerManager = PeerConnectionManager(
      localUsername: username,
      onEnvelope: _onChatEnvelope,
      onPeerState: _onPeerState,
      sendSignal: (to, payload) => _signaling.sendSignal(to: to, payload: payload),
    );
    _mesh = MeshCoordinator(_peerManager!);

    await _signalingSub?.cancel();
    _signalingSub = _signaling.messages.listen(_onSignalingMessage);

    notifyListeners();
  }

  Future<void> _loadChatsFromDb() async {
    final threads = await _db!.listChats();
    for (final thread in threads) {
      _chats[thread.id] = thread;
      _messagesByChat[thread.id] = await _db!.messagesForChat(thread.id);
    }
  }

  Future<void> disconnect() async {
    await _signalingSub?.cancel();
    await _peerManager?.disconnectAll();
    await _signaling.disconnect();
    notifyListeners();
  }

  Future<Contact> lookupContact(String username) async {
    final result = await _signaling.lookup(username);
    final contact = Contact(
      username: result.username,
      online: result.online,
      identityKey: result.identityKey,
    );
    _contacts[username] = contact;
    if (result.identityKey != null) {
      _remoteIdentityKeys[username] = result.identityKey!;
    }
    notifyListeners();
    return contact;
  }

  Future<void> startDirectChat(String peerUsername) async {
    final chatId = _directChatId(peerUsername);
    if (!_chats.containsKey(chatId)) {
      final thread = ChatThread(
        id: chatId,
        title: peerUsername,
        isGroup: false,
        members: [peerUsername],
      );
      _chats[chatId] = thread;
      _messagesByChat[chatId] = [];
      await _db?.upsertChat(thread);
    }

    final contact = await lookupContact(peerUsername);
    if (!contact.online) {
      notifyListeners();
      return;
    }

    await _peerManager!.connectToPeer(peerUsername);
    notifyListeners();
  }

  Future<void> sendDirectMessage(String peerUsername, String body) async {
    final chatId = _directChatId(peerUsername);
    final messageId = _uuid.v4();
    final timestamp = DateTime.now().millisecondsSinceEpoch;

    final ciphertext = await _crypto.encryptDirect(peerUsername, body);

    final envelope = ChatEnvelope(
      type: ChatEnvelopeTypes.directMessage,
      senderId: _username!,
      ciphertext: ciphertext,
      timestamp: timestamp,
      messageId: messageId,
    );

    await _peerManager!.sendEnvelope(peerUsername, envelope);

    final message = ChatMessage(
      id: messageId,
      chatId: chatId,
      senderId: _username!,
      body: body,
      timestamp: timestamp,
      isOutgoing: true,
      delivered: false,
    );
    await _appendMessage(message);
  }

  Future<void> createGroup({
    required String groupName,
    required List<String> members,
  }) async {
    final groupId = _uuid.v4();
    final allMembers = {...members, _username!}.toList();

    final thread = ChatThread(
      id: groupId,
      title: groupName,
      isGroup: true,
      members: allMembers,
    );
    _chats[groupId] = thread;
    _messagesByChat[groupId] = [];
    await _db?.upsertChat(thread);

    final invite = GroupInvitePayload(
      groupId: groupId,
      groupName: groupName,
      members: allMembers,
      creator: _username!,
    );

    for (final member in members) {
      if (member == _username) continue;
      _signaling.sendGroupInvite(to: member, payload: invite);
    }

    await _mesh!.ensureMesh(
      groupId: groupId,
      localUsername: _username!,
      members: allMembers,
    );

  final distribution = await _crypto.createSenderKeyDistributionBase64(groupId);
    for (final member in members) {
      if (member == _username || !_peerManager!.isPeerConnected(member)) {
        continue;
      }
      await _peerManager!.sendEnvelope(
        member,
        ChatEnvelope(
          type: ChatEnvelopeTypes.senderKeyDistribution,
          senderId: _username!,
          ciphertext: distribution,
          timestamp: DateTime.now().millisecondsSinceEpoch,
          groupId: groupId,
        ),
      );
    }

    notifyListeners();
  }

  Future<void> sendGroupMessage(String groupId, String body) async {
    final thread = _chats[groupId];
    if (thread == null) return;

    final messageId = _uuid.v4();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final ciphertext = await _crypto.encryptGroup(groupId, body);

    final envelope = ChatEnvelope(
      type: ChatEnvelopeTypes.groupMessage,
      senderId: _username!,
      ciphertext: ciphertext,
      timestamp: timestamp,
      groupId: groupId,
      messageId: messageId,
    );

    for (final member in thread.members) {
      if (member == _username) continue;
      if (_peerManager!.isPeerConnected(member)) {
        await _peerManager!.sendEnvelope(member, envelope);
      }
    }

    final message = ChatMessage(
      id: messageId,
      chatId: groupId,
      senderId: _username!,
      body: body,
      timestamp: timestamp,
      isOutgoing: true,
      delivered: false,
      isGroup: true,
    );
    await _appendMessage(message);
  }

  String? safetyNumberFor(String peerUsername) {
    final keyB64 = _remoteIdentityKeys[peerUsername];
    if (keyB64 == null) return null;
    return _crypto.safetyNumber(peerUsername, base64Decode(keyB64));
  }

  Future<void> _onSignalingMessage(SignalingEnvelope envelope) async {
    switch (envelope.type) {
      case ProtocolTypes.signal:
        final from = envelope.from;
        if (from == null || envelope.payload == null) return;
        final payload = SignalPayload.fromJson(envelope.payload!);
        switch (payload.kind) {
          case 'offer':
            await _peerManager?.handleOffer(from, payload);
            _signaling.sendPreKeyBundle(
              to: from,
              bundleBase64: await _crypto.createPreKeyBundleBase64(),
            );
          case 'answer':
            await _peerManager?.handleAnswer(from, payload);
          case 'ice':
            await _peerManager?.handleIceCandidate(from, payload);
        }
      case ProtocolTypes.preKeyBundle:
        final from = envelope.from;
        if (from == null || envelope.payload == null) return;
        final bundle = PreKeyBundlePayload.fromJson(envelope.payload!);
        await _crypto.processRemoteBundle(from, bundle.bundle);
      case ProtocolTypes.groupInvite:
        await _handleGroupInvite(envelope);
      case ProtocolTypes.error:
        debugPrint('signaling error: ${envelope.payload}');
    }
    notifyListeners();
  }

  Future<void> _handleGroupInvite(SignalingEnvelope envelope) async {
    final from = envelope.from;
    if (from == null || envelope.payload == null) return;
    final invite = GroupInvitePayload.fromJson(envelope.payload!);

    final thread = ChatThread(
      id: invite.groupId,
      title: invite.groupName,
      isGroup: true,
      members: invite.members,
    );
    _chats[invite.groupId] = thread;
    _messagesByChat.putIfAbsent(invite.groupId, () => []);
    await _db?.upsertChat(thread);

    await _mesh?.ensureMesh(
      groupId: invite.groupId,
      localUsername: _username!,
      members: invite.members,
    );

    _signaling.sendPreKeyBundle(
      to: from,
      bundleBase64: await _crypto.createPreKeyBundleBase64(),
    );
  }

  Future<void> _onChatEnvelope(ChatEnvelope envelope, String peerId) async {
    switch (envelope.type) {
      case ChatEnvelopeTypes.directMessage:
        await _handleDirectMessage(envelope, peerId);
      case ChatEnvelopeTypes.groupMessage:
        await _handleGroupMessage(envelope);
      case ChatEnvelopeTypes.senderKeyDistribution:
        if (envelope.groupId != null) {
          await _crypto.processSenderKeyDistribution(
            envelope.senderId,
            envelope.groupId!,
            envelope.ciphertext,
          );
        }
      case ChatEnvelopeTypes.deliveryAck:
        if (envelope.messageId != null) {
          await _markDelivered(envelope.messageId!);
        }
    }
    notifyListeners();
  }

  Future<void> _handleDirectMessage(ChatEnvelope envelope, String peerId) async {
    final body = await _crypto.decryptDirect(peerId, envelope.ciphertext);
    final chatId = _directChatId(peerId);
    if (!_chats.containsKey(chatId)) {
      final thread = ChatThread(
        id: chatId,
        title: peerId,
        isGroup: false,
        members: [peerId],
      );
      _chats[chatId] = thread;
      _messagesByChat[chatId] = [];
      await _db?.upsertChat(thread);
    }

    final message = ChatMessage(
      id: envelope.messageId ?? _uuid.v4(),
      chatId: chatId,
      senderId: envelope.senderId,
      body: body,
      timestamp: envelope.timestamp,
      isOutgoing: false,
    );
    await _appendMessage(message);

    if (envelope.messageId != null) {
      await _peerManager?.sendEnvelope(
        peerId,
        ChatEnvelope(
          type: ChatEnvelopeTypes.deliveryAck,
          senderId: _username!,
          ciphertext: '',
          timestamp: DateTime.now().millisecondsSinceEpoch,
          messageId: envelope.messageId,
        ),
      );
    }
  }

  Future<void> _handleGroupMessage(ChatEnvelope envelope) async {
    if (envelope.groupId == null) return;
    final body = await _crypto.decryptGroup(
      envelope.senderId,
      envelope.groupId!,
      envelope.ciphertext,
    );

    final message = ChatMessage(
      id: envelope.messageId ?? _uuid.v4(),
      chatId: envelope.groupId!,
      senderId: envelope.senderId,
      body: body,
      timestamp: envelope.timestamp,
      isOutgoing: false,
      isGroup: true,
    );
    await _appendMessage(message);
  }

  void _onPeerState(String peerId, bool connected) {
    if (connected) {
      _connectedPeers.add(peerId);
    } else {
      _connectedPeers.remove(peerId);
      _scheduleReconnect(peerId);
    }
    notifyListeners();
  }

  final Map<String, Timer> _reconnectTimers = {};

  void _scheduleReconnect(String peerId) {
    _reconnectTimers[peerId]?.cancel();
    _reconnectTimers[peerId] = Timer(const Duration(seconds: 5), () async {
      final contact = _contacts[peerId];
      if (contact?.online != true) return;
      try {
        await _peerManager?.connectToPeer(peerId);
      } catch (_) {}
    });
  }

  Future<void> _appendMessage(ChatMessage message) async {
    final list = _messagesByChat.putIfAbsent(message.chatId, () => []);
    final idx = list.indexWhere((m) => m.id == message.id);
    if (idx >= 0) {
      list[idx] = message;
    } else {
      list.add(message);
    }
    await _db?.insertMessage(message);
    notifyListeners();
  }

  Future<void> _markDelivered(String messageId) async {
    for (final entry in _messagesByChat.entries) {
      final idx = entry.value.indexWhere((m) => m.id == messageId);
      if (idx >= 0) {
        entry.value[idx] = entry.value[idx].copyWith(delivered: true);
        await _db?.markDelivered(messageId);
        break;
      }
    }
    notifyListeners();
  }

  String _directChatId(String peerUsername) => 'direct:$peerUsername';

  @override
  void dispose() {
    for (final timer in _reconnectTimers.values) {
      timer.cancel();
    }
    _reconnectTimers.clear();
    _signalingSub?.cancel();
    _signaling.dispose();
    _crypto.dispose();
    super.dispose();
  }
}

final chatServiceProvider = ChangeNotifierProvider<ChatService>((ref) {
  final service = ChatService();
  ref.onDispose(service.dispose);
  return service;
});
