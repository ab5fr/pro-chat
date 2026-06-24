import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/chat_service.dart';

String defaultServerUrl() {
  if (kIsWeb) return 'ws://localhost:8080/ws';
  if (Platform.isAndroid) return 'ws://10.0.2.2:8080/ws';
  return 'ws://localhost:8080/ws';
}

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _usernameController = TextEditingController();
  late final TextEditingController _serverController =
      TextEditingController(text: defaultServerUrl());
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _usernameController.dispose();
    _serverController.dispose();
    super.dispose();
  }

  void _useTestUser(String name) {
    setState(() {
      _usernameController.text = name;
      _error = null;
    });
  }

  Future<void> _connect() async {
    final username = _usernameController.text.trim();
    final serverUrl = _serverController.text.trim();

    if (username.length < 3) {
      setState(() => _error = 'Username must be at least 3 characters');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await ref.read(chatServiceProvider).connect(
            serverUrl: serverUrl,
            username: username,
          );
      if (!mounted) return;
      Navigator.of(context).pushReplacementNamed('/home');
    } on StateError catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Secure Chat')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'End-to-end encrypted P2P chat. The server only relays signaling — it never stores messages.',
              style: TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 16),
            Card(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Test on this PC with two windows',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '1. Start the Go server (port 8080)\n'
                      '2. Run scripts/run_two_clients.ps1 (or launch the .exe twice)\n'
                      '3. Connect as alice in one window and bob in the other\n'
                      '4. Each window must use a different username',
                      style: TextStyle(fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        ActionChip(
                          label: const Text('alice'),
                          onPressed: () => _useTestUser('alice'),
                        ),
                        ActionChip(
                          label: const Text('bob'),
                          onPressed: () => _useTestUser('bob'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _usernameController,
              decoration: const InputDecoration(
                labelText: 'Username',
                border: OutlineInputBorder(),
                helperText: 'Must be unique per open window',
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _serverController,
              decoration: const InputDecoration(
                labelText: 'Signaling server (ws://)',
                border: OutlineInputBorder(),
                helperText: 'ws://localhost:8080/ws on Windows/desktop',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _loading ? null : _connect,
              child: _loading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Connect'),
            ),
          ],
        ),
      ),
    );
  }
}
