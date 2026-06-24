import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../services/chat_service.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.chatId});

  final String chatId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    final service = ref.read(chatServiceProvider);
    final chat = service.chats.firstWhere((c) => c.id == widget.chatId);

    _controller.clear();
    try {
      if (chat.isGroup) {
        await service.sendGroupMessage(widget.chatId, text);
      } else {
        final peer = chat.members.first;
        await service.sendDirectMessage(peer, text);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Send failed: $e')),
      );
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final service = ref.watch(chatServiceProvider);
    final chat = service.chats.firstWhere((c) => c.id == widget.chatId);
    final messages = service.messagesFor(widget.chatId);
    final timeFmt = DateFormat.Hm();

    return Scaffold(
      appBar: AppBar(
        title: Text(chat.title),
        actions: [
          if (!chat.isGroup && chat.members.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.verified_user),
              tooltip: 'Safety number',
              onPressed: () => Navigator.of(context).pushNamed(
                '/safety',
                arguments: chat.members.first,
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          if (chat.isGroup)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Text(
                'Members: ${chat.members.join(', ')}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(12),
              itemCount: messages.length,
              itemBuilder: (context, index) {
                final msg = messages[index];
                final align = msg.isOutgoing
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start;
                final color = msg.isOutgoing
                    ? Theme.of(context).colorScheme.primaryContainer
                    : Theme.of(context).colorScheme.surfaceContainerHighest;

                return Column(
                  crossAxisAlignment: align,
                  children: [
                    if (chat.isGroup && !msg.isOutgoing)
                      Padding(
                        padding: const EdgeInsets.only(left: 8, bottom: 2),
                        child: Text(
                          msg.senderId,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.75,
                      ),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(msg.body),
                          const SizedBox(height: 4),
                          Text(
                            '${timeFmt.format(DateTime.fromMillisecondsSinceEpoch(msg.timestamp))}'
                            '${msg.isOutgoing ? (msg.delivered ? ' ✓✓' : ' ✓') : ''}',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      decoration: const InputDecoration(
                        hintText: 'Message',
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _send,
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
