import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'services/app_store_service.dart';
import 'theme/theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppStoreService.loadManagedPackages();
  await AppStoreService.loadGroups();
  // The app scan runs in HomeScreen after the first frame, so the slow
  // PackageManager queries no longer block startup.
  runApp(const CryoApp());
}

class CryoApp extends StatelessWidget {
  const CryoApp({super.key});

  @override
  Widget build(BuildContext context) {
    final materialTheme = MaterialTheme(Typography.material2021().black);

    return MaterialApp(
      title: 'Cryo',
      theme: materialTheme.light(),
      darkTheme: materialTheme.dark(),
      themeMode: ThemeMode.system,
      home: const HomeScreen(),
    );
  }
}
