import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'services/app_store_service.dart';
import 'services/root_app_service.dart';
import 'theme/theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Finish the slow app scan before the first Flutter frame, while the Android
  // launch screen is still visible, so startup needs no spinner.
  await AppStoreService.loadManagedPackages();
  await AppStoreService.loadGroups();
  await RootAppService.getInstalledApps(useCache: false);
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
