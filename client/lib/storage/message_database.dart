import 'dart:io';

import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/models.dart';
import 'sqflite_init.dart';

class MessageDatabase {
  MessageDatabase._(this._db);

  final Database _db;

  static Future<MessageDatabase> open(String dirPath) async {
    await ensureSqfliteInitialized();
    await Directory(dirPath).create(recursive: true);
    final dbPath = join(dirPath, 'messages.db');
    final db = await openDatabase(
      dbPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE messages (
            id TEXT PRIMARY KEY,
            chat_id TEXT NOT NULL,
            sender_id TEXT NOT NULL,
            body TEXT NOT NULL,
            timestamp INTEGER NOT NULL,
            is_outgoing INTEGER NOT NULL,
            delivered INTEGER NOT NULL DEFAULT 0,
            is_group INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE chats (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            is_group INTEGER NOT NULL DEFAULT 0,
            members TEXT NOT NULL DEFAULT '[]'
          )
        ''');
      },
    );
    return MessageDatabase._(db);
  }

  Future<void> upsertChat(ChatThread chat) async {
    await _db.insert(
      'chats',
      {
        'id': chat.id,
        'title': chat.title,
        'is_group': chat.isGroup ? 1 : 0,
        'members': chat.members.join(','),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<ChatThread>> listChats() async {
    final rows = await _db.query('chats', orderBy: 'title ASC');
    return rows
        .map(
          (r) => ChatThread(
            id: r['id'] as String,
            title: r['title'] as String,
            isGroup: (r['is_group'] as int) == 1,
            members: (r['members'] as String).split(',').where((s) => s.isNotEmpty).toList(),
          ),
        )
        .toList();
  }

  Future<void> insertMessage(ChatMessage message) async {
    await _db.insert(
      'messages',
      {
        'id': message.id,
        'chat_id': message.chatId,
        'sender_id': message.senderId,
        'body': message.body,
        'timestamp': message.timestamp,
        'is_outgoing': message.isOutgoing ? 1 : 0,
        'delivered': message.delivered ? 1 : 0,
        'is_group': message.isGroup ? 1 : 0,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> markDelivered(String messageId) async {
    await _db.update(
      'messages',
      {'delivered': 1},
      where: 'id = ?',
      whereArgs: [messageId],
    );
  }

  Future<List<ChatMessage>> messagesForChat(String chatId) async {
    final rows = await _db.query(
      'messages',
      where: 'chat_id = ?',
      whereArgs: [chatId],
      orderBy: 'timestamp ASC',
    );
    return rows
        .map(
          (r) => ChatMessage(
            id: r['id'] as String,
            chatId: r['chat_id'] as String,
            senderId: r['sender_id'] as String,
            body: r['body'] as String,
            timestamp: r['timestamp'] as int,
            isOutgoing: (r['is_outgoing'] as int) == 1,
            delivered: (r['delivered'] as int) == 1,
            isGroup: (r['is_group'] as int) == 1,
          ),
        )
        .toList();
  }
}
