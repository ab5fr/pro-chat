import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:libsignal/libsignal.dart';

const _deviceId = 1;

class CryptoService {
  CryptoService(this._storage);

  final FlutterSecureStorage _storage;

  late ProtocolAddress _localAddress;
  late IdentityKeyPair _identity;
  late int _registrationId;

  late InMemorySessionStore _sessionStore;
  late InMemoryIdentityKeyStore _identityStore;
  late InMemoryPreKeyStore _preKeyStore;
  late InMemorySignedPreKeyStore _signedPreKeyStore;
  late InMemoryKyberPreKeyStore _kyberPreKeyStore;
  late InMemorySenderKeyStore _senderKeyStore;

  int _preKeyId = 1;
  int _signedPreKeyId = 1;
  int _kyberPreKeyId = 1;

  int _bundlePreKeyId = 1;
  int _bundleSignedPreKeyId = 1;
  int _bundleKyberPreKeyId = 1;

  Uint8List? _bundlePreKeyPublic;
  Uint8List? _bundleSignedPreKeyPublic;
  List<int>? _bundleSignedPreKeySignature;
  Uint8List? _bundleKyberPreKeyPublic;
  List<int>? _bundleKyberPreKeySignature;

  bool _initialized = false;

  String? _username;

  bool get isInitialized => _initialized;
  String? get username => _username;

  Future<void> init() async {
    if (_initialized) return;
    await LibSignal.init();
    _sessionStore = InMemorySessionStore();
    _preKeyStore = InMemoryPreKeyStore();
    _signedPreKeyStore = InMemorySignedPreKeyStore();
    _kyberPreKeyStore = InMemoryKyberPreKeyStore();
    _senderKeyStore = InMemorySenderKeyStore();
    _initialized = true;
  }

  Future<void> loadOrCreateIdentity(String username) async {
    await init();
    _username = username;
    _localAddress = ProtocolAddress(name: username, deviceId: _deviceId);

    final identityBytes = await _storage.read(key: 'identity_$username');
    final regIdStr = await _storage.read(key: 'registration_$username');

    if (identityBytes != null && regIdStr != null) {
      _identity = IdentityKeyPair.deserialize(
        bytes: base64Decode(identityBytes),
      );
      _registrationId = int.parse(regIdStr);
    } else {
      _identity = IdentityKeyPair.generate();
      _registrationId = Random.secure().nextInt(0x3fff) + 1;
      await _storage.write(
        key: 'identity_$username',
        value: base64Encode(_identity.serialize()),
      );
      await _storage.write(
        key: 'registration_$username',
        value: _registrationId.toString(),
      );
    }

    _identityStore = InMemoryIdentityKeyStore(_identity, _registrationId);
    await _rotatePreKeys();
  }

  String get identityKeyBase64 => base64Encode(_identity.publicKey);

  ProtocolAddress localAddress() => _localAddress;

  ProtocolAddress remoteAddress(String username) =>
      ProtocolAddress(name: username, deviceId: _deviceId);

  Future<void> _rotatePreKeys() async {
    final preKeyPrivate = PrivateKey.generate();
    final preKeyPublic = preKeyPrivate.getPublicKey();
    final preKeyRecord = PreKeyRecord(
      id: _preKeyId,
      publicKey: preKeyPublic,
      privateKey: preKeyPrivate,
    );
    await _preKeyStore.storePreKey(_preKeyId, preKeyRecord);

    final signedPreKeyPrivate = PrivateKey.generate();
    final signedPreKeyPublic = signedPreKeyPrivate.getPublicKey();
    final identityPrivate = PrivateKey.deserialize(
      bytes: _identity.privateKey.toList(),
    );
    final signedPreKeySignature = identityPrivate.sign(
      message: signedPreKeyPublic.serialize().toList(),
    );
    final timestamp = BigInt.from(DateTime.now().millisecondsSinceEpoch);
    final signedPreKeyRecord = SignedPreKeyRecord(
      id: _signedPreKeyId,
      publicKey: signedPreKeyPublic,
      privateKey: signedPreKeyPrivate,
      signature: signedPreKeySignature.toList(),
      timestamp: timestamp,
    );
    await _signedPreKeyStore.storeSignedPreKey(
      _signedPreKeyId,
      signedPreKeyRecord,
    );

    final kyberKeyPair = KyberKeyPair.generate();
    final kyberPreKey = kyberKeyPair.getPublicKey();
    final kyberPreKeySignature = identityPrivate.sign(
      message: kyberPreKey.serialize().toList(),
    );
    final kyberPreKeyRecord = KyberPreKeyRecord.create(
      id: _kyberPreKeyId,
      keyPair: kyberKeyPair,
      signature: kyberPreKeySignature.toList(),
      timestamp: timestamp,
    );
    await _kyberPreKeyStore.storeKyberPreKey(
      _kyberPreKeyId,
      kyberPreKeyRecord,
    );

    _bundlePreKeyId = _preKeyId;
    _bundleSignedPreKeyId = _signedPreKeyId;
    _bundleKyberPreKeyId = _kyberPreKeyId;

    _bundlePreKeyPublic = preKeyPublic.serialize();
    _bundleSignedPreKeyPublic = signedPreKeyPublic.serialize();
    _bundleSignedPreKeySignature = signedPreKeySignature.toList();
    _bundleKyberPreKeyPublic = kyberPreKey.serialize();
    _bundleKyberPreKeySignature = kyberPreKeySignature.toList();

    _preKeyId++;
    _signedPreKeyId++;
    _kyberPreKeyId++;
  }

  Future<String> createPreKeyBundleBase64() async {
    await _rotatePreKeys();

    PreKeyBundle(
      registrationId: _registrationId,
      deviceId: _deviceId,
      preKeyId: _bundlePreKeyId,
      preKeyPublic: _bundlePreKeyPublic!,
      signedPreKeyId: _bundleSignedPreKeyId,
      signedPreKeyPublic: _bundleSignedPreKeyPublic!.toList(),
      signedPreKeySignature: _bundleSignedPreKeySignature!,
      identityKey: _identity.publicKey.toList(),
      kyberPreKeyId: _bundleKyberPreKeyId,
      kyberPreKeyPublic: _bundleKyberPreKeyPublic!.toList(),
      kyberPreKeySignature: _bundleKyberPreKeySignature!,
    );

    final map = {
      'registration_id': _registrationId,
      'device_id': _deviceId,
      'pre_key_id': _bundlePreKeyId,
      'pre_key_public': base64Encode(_bundlePreKeyPublic!),
      'signed_pre_key_id': _bundleSignedPreKeyId,
      'signed_pre_key_public': base64Encode(_bundleSignedPreKeyPublic!),
      'signed_pre_key_signature': base64Encode(_bundleSignedPreKeySignature!),
      'identity_key': base64Encode(_identity.publicKey),
      'kyber_pre_key_id': _bundleKyberPreKeyId,
      'kyber_pre_key_public': base64Encode(_bundleKyberPreKeyPublic!),
      'kyber_pre_key_signature': base64Encode(_bundleKyberPreKeySignature!),
    };
    return base64Encode(utf8.encode(jsonEncode(map)));
  }

  PreKeyBundle _decodePreKeyBundle(String bundleBase64) {
    final map = jsonDecode(utf8.decode(base64Decode(bundleBase64)))
        as Map<String, dynamic>;
    return PreKeyBundle(
      registrationId: map['registration_id'] as int,
      deviceId: map['device_id'] as int,
      preKeyId: map['pre_key_id'] as int,
      preKeyPublic: base64Decode(map['pre_key_public'] as String),
      signedPreKeyId: map['signed_pre_key_id'] as int,
      signedPreKeyPublic:
          base64Decode(map['signed_pre_key_public'] as String).toList(),
      signedPreKeySignature:
          base64Decode(map['signed_pre_key_signature'] as String).toList(),
      identityKey: base64Decode(map['identity_key'] as String).toList(),
      kyberPreKeyId: map['kyber_pre_key_id'] as int,
      kyberPreKeyPublic:
          base64Decode(map['kyber_pre_key_public'] as String).toList(),
      kyberPreKeySignature:
          base64Decode(map['kyber_pre_key_signature'] as String).toList(),
    );
  }

  SessionCipher _cipher() {
    return SessionCipher(
      localAddress: _localAddress,
      sessionStore: _sessionStore,
      identityKeyStore: _identityStore,
      preKeyStore: _preKeyStore,
      signedPreKeyStore: _signedPreKeyStore,
      kyberPreKeyStore: _kyberPreKeyStore,
    );
  }

  Future<void> processRemoteBundle(String remoteUsername, String bundleBase64) async {
    final remote = remoteAddress(remoteUsername);
    final bundle = _decodePreKeyBundle(bundleBase64);
    final builder = SessionBuilder(
      localAddress: _localAddress,
      sessionStore: _sessionStore,
      identityKeyStore: _identityStore,
    );
    await builder.processPreKeyBundle(remote, bundle);
  }

  Future<String> encryptDirect(String remoteUsername, String plaintext) async {
    final remote = remoteAddress(remoteUsername);
    final encrypted = await _cipher().encrypt(
      remote,
      Uint8List.fromList(utf8.encode(plaintext)),
    );
    return _serializeCiphertext(encrypted);
  }

  Future<String> decryptDirect(String remoteUsername, String ciphertextB64) async {
    final remote = remoteAddress(remoteUsername);
    final message = _deserializeCiphertext(ciphertextB64);
    final decrypted = await _cipher().decrypt(remote, message);
    return utf8.decode(decrypted);
  }

  String _serializeCiphertext(CiphertextMessage message) {
    final map = {
      'message_type': message.type.value,
      'body': base64Encode(message.ciphertext),
    };
    return base64Encode(utf8.encode(jsonEncode(map)));
  }

  CiphertextMessage _deserializeCiphertext(String encoded) {
    final map = jsonDecode(utf8.decode(base64Decode(encoded)))
        as Map<String, dynamic>;
    return CiphertextMessage.fromRaw(
      messageType: map['message_type'] as int,
      ciphertext: base64Decode(map['body'] as String),
    );
  }

  Future<String> createSenderKeyDistributionBase64(String distributionId) async {
    final result = await createSenderKeyDistributionMessageWithCallbacks(
      senderName: _localAddress.name(),
      senderDeviceId: _localAddress.deviceId(),
      distributionId: distributionId,
      loadSenderKey: _loadSenderKey,
      storeSenderKey: _storeSenderKey,
      getIdentityKeyPair: () async => _identity.serialize(),
    );
    return base64Encode(result.distributionMessage);
  }

  Future<void> processSenderKeyDistribution(
    String senderUsername,
    String distributionId,
    String distributionBase64,
  ) async {
    await processSenderKeyDistributionMessageWithCallbacks(
      senderName: senderUsername,
      senderDeviceId: _deviceId,
      distributionId: distributionId,
      distributionMessage: base64Decode(distributionBase64),
      loadSenderKey: _loadSenderKey,
      storeSenderKey: _storeSenderKey,
    );
  }

  Future<String> encryptGroup(
    String distributionId,
    String plaintext,
  ) async {
    final result = await groupEncryptWithCallbacks(
      senderName: _localAddress.name(),
      senderDeviceId: _localAddress.deviceId(),
      distributionId: distributionId,
      plaintext: Uint8List.fromList(utf8.encode(plaintext)),
      loadSenderKey: _loadSenderKey,
      storeSenderKey: _storeSenderKey,
      getIdentityKeyPair: () async => _identity.serialize(),
    );
    return base64Encode(result.ciphertext);
  }

  Future<String> decryptGroup(
    String senderUsername,
    String distributionId,
    String ciphertextBase64,
  ) async {
    final result = await groupDecryptWithCallbacks(
      senderName: senderUsername,
      senderDeviceId: _deviceId,
      distributionId: distributionId,
      ciphertext: base64Decode(ciphertextBase64),
      loadSenderKey: _loadSenderKey,
      storeSenderKey: _storeSenderKey,
    );
    return utf8.decode(result.plaintext);
  }

  Future<Uint8List?> _loadSenderKey(
    String name,
    int deviceId,
    String distributionId,
  ) async {
    final addr = ProtocolAddress(name: name, deviceId: deviceId);
    final keyName = SenderKeyName(addr, distributionId);
    return _senderKeyStore.loadSenderKey(keyName);
  }

  Future<void> _storeSenderKey(
    String name,
    int deviceId,
    String distributionId,
    Uint8List recordBytes,
  ) async {
    final addr = ProtocolAddress(name: name, deviceId: deviceId);
    final keyName = SenderKeyName(addr, distributionId);
    await _senderKeyStore.storeSenderKey(keyName, recordBytes);
  }

  String safetyNumber(String remoteUsername, Uint8List remotePublicKey) {
    final localId = Uint8List.fromList(utf8.encode(_username ?? ''));
    final remoteId = Uint8List.fromList(utf8.encode(remoteUsername));
    final fp = Fingerprint(
      iterations: 5200,
      version: 2,
      localIdentifier: localId,
      localPublicKey: _identity.publicKey,
      remoteIdentifier: remoteId,
      remotePublicKey: remotePublicKey,
    );
    return _formatFingerprint(fp.displayString());
  }

  String _formatFingerprint(String fingerprint) {
    final buffer = StringBuffer();
    for (var i = 0; i < fingerprint.length; i += 5) {
      if (i > 0) buffer.write(' ');
      final end = (i + 5 < fingerprint.length) ? i + 5 : fingerprint.length;
      buffer.write(fingerprint.substring(i, end));
    }
    return buffer.toString();
  }

  void dispose() {
    if (_initialized) {
      LibSignal.cleanup();
      _initialized = false;
    }
  }
}
