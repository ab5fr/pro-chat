class ProtocolTypes {
  static const register = 'register';
  static const registered = 'registered';
  static const lookup = 'lookup';
  static const lookupResult = 'lookup_result';
  static const signal = 'signal';
  static const preKeyBundle = 'prekey_bundle';
  static const groupInvite = 'group_invite';
  static const error = 'error';
  static const ack = 'ack';
}

class ChatEnvelopeTypes {
  static const directMessage = 'direct_message';
  static const groupMessage = 'group_message';
  static const deliveryAck = 'delivery_ack';
  static const senderKeyDistribution = 'sender_key_distribution';
}
