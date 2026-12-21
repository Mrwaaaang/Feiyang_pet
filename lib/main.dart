import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/app_logger.dart';
import 'core/update_service.dart';
import 'core/window_service.dart';
import 'plugins/chat_service.dart';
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
      final chat = ChatService(plugins: plugins);
      final update = UpdateService();
      await config.load();
      await focus.load();
      await schedule.load();
      await dropHub.init();
      await plugins.init();
      await chat.load();
      await update.load();

      // 应用启动时拉起已启用且可加载的 chat 插件服务（无则保持「未启用」状态）。
      unawaited(chat.start());

      await WindowService.instance.setupPetWindow(position: config.position);

      runApp(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ConfigProvider>.value(value: config),
            ChangeNotifierProvider<FocusProvider>.value(value: focus),
            ChangeNotifierProvider<ScheduleProvider>.value(value: schedule),
            ChangeNotifierProvider<DropHubService>.value(value: dropHub),
            ChangeNotifierProvider<PluginService>.value(value: plugins),
            ChangeNotifierProvider<ChatService>.value(value: chat),
            ChangeNotifierProvider<UpdateService>.value(value: update),
          ],
          child: const FeiyangPetApp(),
        ),
      );

      // 启动后延迟静默检查更新（自动检查可在设置里关闭，每次会话最多一次）。
      unawaited(
        Future<void>.delayed(const Duration(seconds: 8), () async {
          try {
            await update.maybeAutoCheck();
          } catch (e, st) {
            AppLogger.logError('UpdateService.maybeAutoCheck', e, st);
          }
        }),
      );
    },
    (error, stack) {
      AppLogger.logError('UncaughtZone', error, stack);
    },
  );
}
