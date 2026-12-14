import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'fy/fy.dart';
import 'pet/pet_shell.dart';
import 'providers/config_provider.dart';

class FeiyangPetApp extends StatelessWidget {
  const FeiyangPetApp({super.key});

  @override
  Widget build(BuildContext context) {
    final config = context.watch<ConfigProvider>();

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '飞扬娘',
      theme: FyTheme.light(),
      darkTheme: FyTheme.dark(),
      themeMode: config.themeMode,
      home: const PetShell(),
    );
  }
}
