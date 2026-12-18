import 'package:flutter/material.dart';

import 'app.dart';
import 'core/auth.dart';
import 'core/i18n.dart';
import 'core/sockets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await auth.load();
  await i18n.load();
  notificationSocket.start();
  runApp(const EventPassApp());
}
