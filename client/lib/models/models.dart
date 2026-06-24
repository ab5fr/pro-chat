class SignalingEnvelope {
  SignalingEnvelope({
    required this.type,
    this.from,
    this.to,
    this.payload,
  });

  final String type;
  final String? from;
  final String? to;
  final Map<String, dynamic>? payload;

  Map<String, dynamic> toJson() => {
        'type': type,
        if (from != null) 'from': from,
        if (to != null) 'to': to,
        if (payload != null) 'payload': payload,
      };

  factory SignalingEnvelope.fromJson(Map<String, dynamic> json) {
    return SignalingEnvelope(
      type: json['type'] as String,
      from: json['from'] as String?,
      to: json['to'] as String?,
      payload: json['payload'] as Map<String, dynamic>?,
    );
  }
}

class RegisterPayload {
  RegisterPayload({required this.username, required this.identityKey});

  final String username;
  final String identityKey;

  Map<String, dynamic> toJson() => {
        'username': username,
        'identity_key': identityKey,
      };
}

class LookupPayload {
  LookupPayload({required this.username});

  final String username;

  Map<String, dynamic> toJson() => {'username': username};
}

class LookupResultPayload {
  LookupResultPayload({
    required this.username,
    required this.online,
    this.identityKey,
  });

  final String username;
  final bool online;
  final String? identityKey;

  factory LookupResultPayload.fromJson(Map<String, dynamic> json) {
    return LookupResultPayload(
      username: json['username'] as String,
      online: json['online'] as bool? ?? false,
      identityKey: json['identity_key'] as String?,
    );
  }
}

class SignalPayload {
  SignalPayload({
    required this.kind,
    this.sdp,
    this.candidate,
    this.sdpMid,
    this.sdpMLineIndex,
    this.groupId,
  });

  final String kind;
  final String? sdp;
  final String? candidate;
  final String? sdpMid;
  final int? sdpMLineIndex;
  final String? groupId;

  Map<String, dynamic> toJson() => {
        'kind': kind,
        if (sdp != null) 'sdp': sdp,
        if (candidate != null) 'candidate': candidate,
        if (sdpMid != null) 'sdp_mid': sdpMid,
        if (sdpMLineIndex != null) 'sdp_mline_index': sdpMLineIndex,
        if (groupId != null) 'group_id': groupId,
      };

  factory SignalPayload.fromJson(Map<String, dynamic> json) {
    return SignalPayload(
      kind: json['kind'] as String,
      sdp: json['sdp'] as String?,
      candidate: json['candidate'] as String?,
      sdpMid: json['sdp_mid'] as String?,
      sdpMLineIndex: json['sdp_mline_index'] as int?,
      groupId: json['group_id'] as String?,
    );
  }
}

class PreKeyBundlePayload {
  PreKeyBundlePayload({required this.bundle});

  final String bundle;

  Map<String, dynamic> toJson() => {'bundle': bundle};

  factory PreKeyBundlePayload.fromJson(Map<String, dynamic> json) {
    return PreKeyBundlePayload(bundle: json['bundle'] as String);
  }
}

class GroupInvitePayload {
  GroupInvitePayload({
    required this.groupId,
    required this.groupName,
    required this.members,
    required this.creator,
  });

  final String groupId;
  final String groupName;
  final List<String> members;
  final String creator;

  Map<String, dynamic> toJson() => {
        'group_id': groupId,
        'group_name': groupName,
        'members': members,
        'creator': creator,
      };

  factory GroupInvitePayload.fromJson(Map<String, dynamic> json) {
    return GroupInvitePayload(
      groupId: json['group_id'] as String,
      groupName: json['group_name'] as String,
      members: (json['members'] as List<dynamic>).cast<String>(),
      creator: json['creator'] as String,
    );
  }
}

class ChatEnvelope {
  ChatEnvelope({
    required this.type,
    required this.senderId,
    required this.ciphertext,
    required this.timestamp,
    this.groupId,
    this.messageId,
  });

  final String type;
  final String senderId;
  final String ciphertext;
  final int timestamp;
  final String? groupId;
  final String? messageId;

  Map<String, dynamic> toJson() => {
        'type': type,
        if (groupId != null) 'group_id': groupId,
        'sender_id': senderId,
        'ciphertext': ciphertext,
        'timestamp': timestamp,
        if (messageId != null) 'message_id': messageId,
      };

  factory ChatEnvelope.fromJson(Map<String, dynamic> json) {
    return ChatEnvelope(
      type: json['type'] as String,
      senderId: json['sender_id'] as String,
      ciphertext: json['ciphertext'] as String,
      timestamp: json['timestamp'] as int,
      groupId: json['group_id'] as String?,
      messageId: json['message_id'] as String?,
    );
  }
}

class ChatMessage {
  ChatMessage({
    required this.id,
    required this.chatId,
    required this.senderId,
    required this.body,
    required this.timestamp,
    required this.isOutgoing,
    this.delivered = false,
    this.isGroup = false,
  });

  final String id;
  final String chatId;
  final String senderId;
  final String body;
  final int timestamp;
  final bool isOutgoing;
  final bool delivered;
  final bool isGroup;

  ChatMessage copyWith({bool? delivered}) {
    return ChatMessage(
      id: id,
      chatId: chatId,
      senderId: senderId,
      body: body,
      timestamp: timestamp,
      isOutgoing: isOutgoing,
      delivered: delivered ?? this.delivered,
      isGroup: isGroup,
    );
  }
}

class Contact {
  Contact({
    required this.username,
    required this.online,
    this.identityKey,
  });

  final String username;
  final bool online;
  final String? identityKey;
}

class ChatThread {
  ChatThread({
    required this.id,
    required this.title,
    required this.isGroup,
    this.members = const [],
  });

  final String id;
  final String title;
  final bool isGroup;
  final List<String> members;
}
