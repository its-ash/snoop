import 'package:flutter/material.dart';
import 'package:theme/theme.dart';

import 'screens/home_screen.dart';
import 'services.dart';
import 'settings/settings_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await SettingsStore.load();
  runApp(SnoopApp(services: Services.real(settings)));
}

class SnoopApp extends StatelessWidget {
  const SnoopApp({super.key, required this.services});

  final Services services;

  @override
  Widget build(BuildContext context) {
    return UiApp(
      title: 'Snoop',
      home: HomeScreen(services: services),
    );
  }
}
