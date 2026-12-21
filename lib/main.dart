import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/app_logger.dart';
import 'core/window_service.dart';
import 'plugins/plugin_registry.dart';
import 'providers/config_provider.dart';
import 'providers/focus_provider.dart';
import 'providers/schedule_provider.dart';
import 'toolbox/drop_hub_service.dart';

Future<void> main() async {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      FlutterError.onError = (details) {
        FlutterError.presentError(details);
        AppLogger.logError(
          'FlutterError',
          details.exception,
          details.stack,
        );
      };

      PlatformDispatcher.instance.onError = (error, stack) {
        AppLogger.logError('PlatformDispatcher', error, stack);
        return true;
      };

      // 先读配置，再建窗口：窗口位置依赖上次保存的坐标。
      final config = ConfigProvider();
      final focus = FocusProvider();
      final schedule = ScheduleProvider();
      final dropHub = DropHubService();
      final plugins = PluginService();
      await config.load();
      await focus.load();
      await schedule.load();
      await dropHub.init();
      await plugins.init();

      await WindowService.instance.setupPetWindow(position: config.position);

      runApp(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ConfigProvider>.value(value: config),
            ChangeNotifierProvider<FocusProvider>.value(value: focus),
            ChangeNotifierProvider<ScheduleProvider>.value(value: schedule),
            ChangeNotifierProvider<DropHubService>.value(value: dropHub),
            ChangeNotifierProvider<PluginService>.value(value: plugins),
          ],
          child: const FeiyangPetApp(),
        ),
      );
    },
    (error, stack) {
      AppLogger.logError('UncaughtZone', error, stack);
    },
  );
}
