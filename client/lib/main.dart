import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'storage/sqflite_init.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ensureSqfliteInitialized();
  runApp(const ProviderScope(child: PhoneApp()));
}
