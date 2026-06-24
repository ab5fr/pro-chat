import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/chat_service.dart';

class SafetyNumberScreen extends ConsumerStatefulWidget {
  const SafetyNumberScreen({super.key, required this.peerUsername});

  final String peerUsername;

  @override
  ConsumerState<SafetyNumberScreen> createState() => _SafetyNumberScreenState();
}

class _SafetyNumberScreenState extends ConsumerState<SafetyNumberScreen> {
  String? _safetyNumber;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final service = ref.read(chatServiceProvider);
    await service.lookupContact(widget.peerUsername);
    setState(() {
      _safetyNumber = service.safetyNumberFor(widget.peerUsername);
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Safety number — ${widget.peerUsername}')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Compare this number with your contact out-of-band (phone call, in person) to verify their identity.',
                  ),
                  const SizedBox(height: 24),
                  if (_safetyNumber != null)
                    SelectableText(
                      _safetyNumber!,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontFamily: 'monospace',
                            letterSpacing: 2,
                          ),
                      textAlign: TextAlign.center,
                    )
                  else
                    const Text(
                      'Contact identity key not available. Ensure they are online and you have chatted.',
                    ),
                ],
              ),
      ),
    );
  }
}
