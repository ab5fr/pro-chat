import 'dart:async';
import 'dart:convert';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../models/models.dart';

typedef ChatEnvelopeHandler = void Function(ChatEnvelope envelope, String peerId);
typedef PeerStateHandler = void Function(String peerId, bool connected);

class PeerConnectionManager {
  PeerConnectionManager({
    required this.localUsername,
    required this.onEnvelope,
    required this.onPeerState,
    required this.sendSignal,
  });

  final String localUsername;
  final ChatEnvelopeHandler onEnvelope;
  final PeerStateHandler onPeerState;
  final void Function(String to, SignalPayload payload) sendSignal;

  final Map<String, RTCPeerConnection> _peers = {};
  final Map<String, RTCDataChannel> _channels = {};
  final Map<String, List<RTCIceCandidate>> _pendingCandidates = {};

  static const _iceServers = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
    ],
  };

  Future<void> connectToPeer(String peerId, {String? groupId}) async {
    if (_peers.containsKey(peerId)) return;

    final pc = await createPeerConnection(_iceServers);
    _peers[peerId] = pc;
    _wirePeer(peerId, pc);

    final channel = await pc.createDataChannel(
      'chat',
      RTCDataChannelInit()..ordered = true,
    );
    _channels[peerId] = channel;
    _wireChannel(peerId, channel);

    final offer = await pc.createOffer();
    await pc.setLocalDescription(offer);
    sendSignal(
      peerId,
      SignalPayload(kind: 'offer', sdp: offer.sdp, groupId: groupId),
    );
  }

  Future<void> handleOffer(String peerId, SignalPayload payload) async {
    var pc = _peers[peerId];
    if (pc == null) {
      pc = await createPeerConnection(_iceServers);
      _peers[peerId] = pc;
      _wirePeer(peerId, pc);

      pc.onDataChannel = (channel) {
        _channels[peerId] = channel;
        _wireChannel(peerId, channel);
      };
    }

    await pc.setRemoteDescription(
      RTCSessionDescription(payload.sdp, 'offer'),
    );

    final answer = await pc.createAnswer();
    await pc.setLocalDescription(answer);
    sendSignal(
      peerId,
      SignalPayload(kind: 'answer', sdp: answer.sdp, groupId: payload.groupId),
    );

    await _flushPendingCandidates(peerId, pc);
  }

  Future<void> handleAnswer(String peerId, SignalPayload payload) async {
    final pc = _peers[peerId];
    if (pc == null) return;
    await pc.setRemoteDescription(
      RTCSessionDescription(payload.sdp, 'answer'),
    );
    await _flushPendingCandidates(peerId, pc);
  }

  Future<void> handleIceCandidate(String peerId, SignalPayload payload) async {
    final candidate = RTCIceCandidate(
      payload.candidate,
      payload.sdpMid,
      payload.sdpMLineIndex,
    );
    final pc = _peers[peerId];
    if (pc == null) {
      _pendingCandidates.putIfAbsent(peerId, () => []).add(candidate);
      return;
    }
    final remote = await pc.getRemoteDescription();
    if (remote == null) {
      _pendingCandidates.putIfAbsent(peerId, () => []).add(candidate);
      return;
    }
    await pc.addCandidate(candidate);
  }

  Future<void> _flushPendingCandidates(String peerId, RTCPeerConnection pc) async {
    final pending = _pendingCandidates.remove(peerId);
    if (pending == null) return;
    for (final c in pending) {
      await pc.addCandidate(c);
    }
  }

  void _wirePeer(String peerId, RTCPeerConnection pc) {
    pc.onIceCandidate = (candidate) {
      if (candidate.candidate == null) return;
      sendSignal(
        peerId,
        SignalPayload(
          kind: 'ice',
          candidate: candidate.candidate,
          sdpMid: candidate.sdpMid,
          sdpMLineIndex: candidate.sdpMLineIndex,
        ),
      );
    };

    pc.onConnectionState = (state) {
      final connected = state == RTCPeerConnectionState.RTCPeerConnectionStateConnected;
      onPeerState(peerId, connected);
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateClosed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        _removePeer(peerId);
      }
    };
  }

  void _wireChannel(String peerId, RTCDataChannel channel) {
    channel.onMessage = (message) {
      final text = message.text;
      if (text.isEmpty) return;
      try {
        final json = jsonDecode(text) as Map<String, dynamic>;
        final envelope = ChatEnvelope.fromJson(json);
        onEnvelope(envelope, peerId);
      } catch (_) {}
    };
  }

  Future<void> sendEnvelope(String peerId, ChatEnvelope envelope) async {
    final channel = _channels[peerId];
    if (channel == null || channel.state != RTCDataChannelState.RTCDataChannelOpen) {
      throw StateError('no open channel to $peerId');
    }
    await channel.send(RTCDataChannelMessage(jsonEncode(envelope.toJson())));
  }

  bool isPeerConnected(String peerId) {
    final channel = _channels[peerId];
    return channel?.state == RTCDataChannelState.RTCDataChannelOpen;
  }

  Future<void> disconnectPeer(String peerId) async {
    await _removePeer(peerId);
  }

  Future<void> disconnectAll() async {
    final peers = _peers.keys.toList();
    for (final peer in peers) {
      await _removePeer(peer);
    }
  }

  Future<void> _removePeer(String peerId) async {
    final channel = _channels.remove(peerId);
    await channel?.close();
    final pc = _peers.remove(peerId);
    await pc?.close();
    _pendingCandidates.remove(peerId);
    onPeerState(peerId, false);
  }
}
