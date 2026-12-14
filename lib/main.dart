import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/window_service.dart';
import 'providers/config_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await WindowService.instance.setupPetWindow();

  final config = ConfigProvider();
  await config.load();

  runApp(
    ChangeNotifierProvider<ConfigProvider>.value(
      value: config,
      child: const FeiyangPetApp(),
    ),
  );
}
