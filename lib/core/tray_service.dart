import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tray_manager/tray_manager.dart';

import 'app_logger.dart';

/// 系统托盘。
///
/// 桌宠窗口不进任务栏，托盘是唯一的常驻入口：
/// 左键单击显示/隐藏，右键弹出菜单提供专注与退出。
class TrayService with TrayListener {
  TrayService({
    required this.onToggleVisibility,
    required this.onToggleFocus,
    required this.onOpenPanel,
    required this.onQuit,
    required this.focusLabel,
    this.toggleLabel,
  });

  final void Function() onToggleVisibility;
  final void Function() onToggleFocus;
  final void Function() onOpenPanel;
  final void Function() onQuit;

  /// 菜单里的专注项文案随计时状态变化。
  final String Function() focusLabel;

  /// 菜单里的显隐项文案（为空时退回通用「显示 / 隐藏」）。
  final String Function()? toggleLabel;

  Future<void> init() async {
    try {
      Directory dir;
      try {
        dir = await getApplicationSupportDirectory();
      } catch (_) {
        dir = await getTemporaryDirectory();
      }
      if (!dir.existsSync()) {
        await dir.create(recursive: true);
      }
      final file = File('${dir.path}${Platform.pathSeparator}feiyang_tray.ico');
      final data = await rootBundle.load('assets/icon/tray.ico');
      await file.writeAsBytes(data.buffer.asUint8List(), flush: true);

      await trayManager.setIcon(file.path);
      await trayManager.setToolTip('飞扬娘桌面助手');
      trayManager.addListener(this);
      await refreshMenu();
    } catch (e, st) {
      AppLogger.logError('TrayService.init', e, st);
    }
  }

  Future<void> refreshMenu() async {
    try {
      await trayManager.setContextMenu(
        Menu(
          items: [
            MenuItem(
              key: 'toggle',
              label: toggleLabel?.call() ?? '显示 / 隐藏',
            ),
            MenuItem(key: 'focus', label: focusLabel()),
            MenuItem(key: 'panel', label: '打开面板'),
            MenuItem.separator(),
            MenuItem(key: 'quit', label: '退出'),
          ],
        ),
      );
    } catch (e, st) {
      AppLogger.logError('TrayService.refreshMenu', e, st);
    }
  }

  @override
  void onTrayIconMouseDown() => onToggleVisibility();

  @override
  void onTrayIconRightMouseDown() {
    unawaited(trayManager.popUpContextMenu());
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'toggle':
        onToggleVisibility();
        break;
      case 'focus':
        onToggleFocus();
        break;
      case 'panel':
        onOpenPanel();
        break;
      case 'quit':
        onQuit();
        break;
    }
  }

  Future<void> dispose() async {
    trayManager.removeListener(this);
    await trayManager.destroy();
  }
}
