import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../models/models.dart';
import '../models/protocol_types.dart';

typedef SignalingCallback = void Function(SignalingEnvelope envelope);

class SignalingClient {
  SignalingClient();

  WebSocketChannel? _channel;
  StreamSubscription? _subscription;
  final _controller = StreamController<SignalingEnvelope>.broadcast();

  Stream<SignalingEnvelope> get messages => _controller.stream;

  bool get isConnected => _channel != null;

  Future<void> connect({
    required String serverUrl,
    required String username,
    required String identityKeyBase64,
  }) async {
    await disconnect();
    final uri = Uri.parse(serverUrl);
    _channel = WebSocketChannel.connect(uri);

    final register = SignalingEnvelope(
      type: ProtocolTypes.register,
      payload: RegisterPayload(
        username: username,
        identityKey: identityKeyBase64,
      ).toJson(),
    );
    _channel!.sink.add(jsonEncode(register.toJson()));

    _subscription = _channel!.stream.listen(
      (data) {
        final json = jsonDecode(data as String) as Map<String, dynamic>;
        _controller.add(SignalingEnvelope.fromJson(json));
      },
      onError: (Object e) => _controller.addError(e),
      onDone: () {
        _channel = null;
      },
    );

    final response = await messages.firstWhere(
      (m) =>
          m.type == ProtocolTypes.registered ||
          m.type == ProtocolTypes.error,
    );
    if (response.type == ProtocolTypes.error) {
      final message = response.payload?['message'] as String? ??
          response.payload?['code'] as String? ??
          'registration failed';
      throw StateError(message);
    }
  }

  Future<void> disconnect() async {
    await _subscription?.cancel();
    await _channel?.sink.close();
    _channel = null;
    _subscription = null;
  }

  void send(SignalingEnvelope envelope) {
    final channel = _channel;
    if (channel == null) {
      throw StateError('not connected');
    }
    channel.sink.add(jsonEncode(envelope.toJson()));
  }

  Future<LookupResultPayload> lookup(String username) async {
    send(SignalingEnvelope(
      type: ProtocolTypes.lookup,
      payload: LookupPayload(username: username).toJson(),
    ));
    final result = await messages.firstWhere(
      (m) =>
          m.type == ProtocolTypes.lookupResult &&
          m.payload?['username'] == username,
    );
    return LookupResultPayload.fromJson(result.payload!);
  }

  void sendSignal({
    required String to,
    required SignalPayload payload,
  }) {
    send(SignalingEnvelope(
      type: ProtocolTypes.signal,
      to: to,
      payload: payload.toJson(),
    ));
  }

  void sendPreKeyBundle({required String to, required String bundleBase64}) {
    send(SignalingEnvelope(
      type: ProtocolTypes.preKeyBundle,
      to: to,
      payload: PreKeyBundlePayload(bundle: bundleBase64).toJson(),
    ));
  }

  void sendGroupInvite({
    required String to,
    required GroupInvitePayload payload,
  }) {
    send(SignalingEnvelope(
      type: ProtocolTypes.groupInvite,
      to: to,
      payload: payload.toJson(),
    ));
  }

  void dispose() {
    disconnect();
    _controller.close();
  }
}
