import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'screens/chat_screen.dart';
import 'screens/contacts_screen.dart';
import 'screens/create_group_screen.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/safety_number_screen.dart';

class PhoneApp extends ConsumerWidget {
  const PhoneApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'Secure Chat',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      initialRoute: '/',
      routes: {
        '/': (context) => const OnboardingScreen(),
        '/home': (context) => const HomeScreen(),
        '/contacts': (context) => const ContactsScreen(),
        '/create-group': (context) => const CreateGroupScreen(),
      },
      onGenerateRoute: (settings) {
        if (settings.name == '/chat') {
          final chatId = settings.arguments as String;
          return MaterialPageRoute(
            builder: (_) => ChatScreen(chatId: chatId),
          );
        }
        if (settings.name == '/safety') {
          final peer = settings.arguments as String;
          return MaterialPageRoute(
            builder: (_) => SafetyNumberScreen(peerUsername: peer),
          );
        }
        return null;
      },
    );
  }
}
