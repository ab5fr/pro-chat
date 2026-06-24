import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/chat_service.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(chatServiceProvider);
    final chats = service.chats;

    return Scaffold(
      appBar: AppBar(
        title: Text('Chats (${service.username})'),
        actions: [
          IconButton(
            icon: const Icon(Icons.group_add),
            onPressed: () => Navigator.of(context).pushNamed('/create-group'),
          ),
          IconButton(
            icon: const Icon(Icons.person_add),
            onPressed: () => Navigator.of(context).pushNamed('/contacts'),
          ),
        ],
      ),
      body: chats.isEmpty
          ? const Center(
              child: Text('No chats yet. Add a contact to start.'),
            )
          : ListView.builder(
              itemCount: chats.length,
              itemBuilder: (context, index) {
                final chat = chats[index];
                return ListTile(
                  leading: CircleAvatar(
                    child: Icon(chat.isGroup ? Icons.group : Icons.person),
                  ),
                  title: Text(chat.title),
                  subtitle: Text(
                    chat.isGroup
                        ? '${chat.members.length} members'
                        : chat.members.isNotEmpty &&
                                service.connectedPeers.contains(chat.members.first)
                            ? 'Connected'
                            : 'Offline',
                  ),
                  onTap: () => Navigator.of(context).pushNamed(
                    '/chat',
                    arguments: chat.id,
                  ),
                );
              },
            ),
    );
  }
}
