import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'chat/chat_center.dart';
import 'core/window_service.dart';
import 'providers/config_provider.dart';
import 'providers/focus_provider.dart';
import 'providers/schedule_provider.dart';
import 'toolbox/drop_hub_service.dart';
import 'update/update_center.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 先读配置，再建窗口：窗口位置依赖上次保存的坐标。
  final config = ConfigProvider();
  final focus = FocusProvider();
  final schedule = ScheduleProvider();
  final dropHub = DropHubService();
  final updates = UpdateCenter(config: config);
  final chat = ChatCenter(updates: updates, config: config);
  await config.load();
  await focus.load();
  await schedule.load();
  await dropHub.init();
  try {
    await updates.initialize();
  } catch (_) {
    // 更新服务初始化失败不影响桌宠启动，可在「关于 → 软件更新」重试。
  }

  await WindowService.instance.setupPetWindow(position: config.position);
  WindowService.instance.beforeQuit = chat.shutdown;

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ConfigProvider>.value(value: config),
        ChangeNotifierProvider<FocusProvider>.value(value: focus),
        ChangeNotifierProvider<ScheduleProvider>.value(value: schedule),
        ChangeNotifierProvider<DropHubService>.value(value: dropHub),
        ChangeNotifierProvider<UpdateCenter>.value(value: updates),
        ChangeNotifierProvider<ChatCenter>.value(value: chat),
      ],
      child: const FeiyangPetApp(),
    ),
  );
}
