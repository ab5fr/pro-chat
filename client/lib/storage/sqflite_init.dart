import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

bool _initialized = false;

/// sqflite uses native plugins on mobile; desktop needs sqflite_common_ffi.
Future<void> ensureSqfliteInitialized() async {
  if (_initialized) return;
  if (!kIsWeb &&
      (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  _initialized = true;
}
