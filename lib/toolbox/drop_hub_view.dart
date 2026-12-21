import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../fy/fy.dart';
import '../plugins/plugin_registry.dart';
import 'drop_hub_models.dart';
import 'drop_hub_service.dart';
import 'text_micro_tools.dart';

class DropHubView extends StatefulWidget {
  const DropHubView({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  State<DropHubView> createState() => _DropHubViewState();
}

class _DropHubViewState extends State<DropHubView> {
  final _textController = TextEditingController();
  String? _statusMessage;
  String? _inspectingPath;
  List<LockingProcessInfo> _lockingProcesses = const [];
  bool _checkingLocks = false;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _setStatus(String msg) {
    if (!mounted) return;
    setState(() => _statusMessage = msg);
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (text.isEmpty) {
      _setStatus('剪贴板里当前没有纯文本内容');
      return;
    }
    setState(() => _textController.text = text);
    _setStatus('已从剪贴板读取 ${text.length} 个字符');
  }

  Future<void> _copyTextToClipboard(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    _setStatus('已复制$label到剪贴板');
  }

  Future<void> _inspectLocks(String path, DropHubService hub) async {
    setState(() {
      _inspectingPath = path;
      _checkingLocks = true;
      _lockingProcesses = const [];
    });
    final procs = await hub.getLockingProcesses(path);
    if (!mounted) return;
    setState(() {
      _checkingLocks = false;
      _lockingProcesses = procs;
    });
    if (procs.isEmpty) {
      _setStatus('未检测到常规用户进程占用该路径');
    }
  }

  Future<void> _confirmForceDelete(
    BuildContext context,
    DropHubService hub,
    DropStashItem item,
  ) async {
    _setStatus('正在检测占用进程：${item.name}…');
    final locks = await hub.getLockingProcesses(item.path);
    if (!context.mounted) return;

    final autoKillable = locks
        .where((p) => !p.isCritical && !p.isExplorer)
        .toList();
    final protectedLocks = locks
        .where((p) => p.isCritical || p.isExplorer)
        .toList();

    final bodyBuf = StringBuffer()
      ..writeln('将解除占用并彻底粉碎（覆写后永久删除，不经回收站；符号链接仅移除链接本身）：')
      ..writeln(item.path);
    if (autoKillable.isNotEmpty) {
      bodyBuf.writeln('\n检测到以下占用进程，确认后将自动结束以解除占用：');
      for (final p in autoKillable.take(5)) {
        bodyBuf.writeln('• ${p.name} (PID: ${p.pid})');
      }
      if (autoKillable.length > 5) {
        bodyBuf.writeln('• 等共 ${autoKillable.length} 个进程');
      }
    }
    if (protectedLocks.isNotEmpty) {
      bodyBuf.writeln('\n以下系统/资源管理器进程不会被自动结束，若仍被锁定可在下方手动处理：');
      for (final p in protectedLocks.take(3)) {
        bodyBuf.writeln('• ${p.name} (PID: ${p.pid})');
      }
    }
    if (locks.isEmpty) {
      bodyBuf.writeln('\n当前未检测到常规用户进程占用。请确认不是重要文件。');
    }

    final confirmed = await showFyConfirm(
      context,
      en: 'file shredder',
      title: '确认解除占用并粉碎？',
      body: bodyBuf.toString().trim(),
      confirmText: '解除占用并粉碎',
      cancelText: '取消',
      danger: true,
    );
    if (!confirmed || !mounted) return;

    final res = await hub.forceDelete(
      item.path,
      unlockProcesses: true,
      shredContent: true,
    );
    if (!mounted) return;
    if (res.ok) {
      if (_inspectingPath == item.path) {
        setState(() {
          _inspectingPath = null;
          _lockingProcesses = const [];
        });
      }
      _setStatus('${res.displayMessage}：${item.name}');
    } else {
      if (res.status == 'locked') {
        setState(() {
          _inspectingPath = item.path;
          _lockingProcesses = res.remainingLocks;
        });
      }
      _setStatus(res.displayMessage);
    }
  }

  Future<void> _scheduleDeleteOnReboot(
    BuildContext context,
    DropHubService hub,
    String path,
  ) async {
    final confirmed = await showFyConfirm(
      context,
      en: 'reboot delete',
      title: '计划重启后删除？',
      body: '将请求 Windows 在下次重启时自动删除（需管理员权限，不经过回收站）：\n$path',
      confirmText: '加入重启删除',
      cancelText: '取消',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    final res = await hub.forceDelete(
      path,
      unlockProcesses: false,
      shredContent: false,
      scheduleOnReboot: true,
    );
    if (!mounted) return;
    _setStatus(res.displayMessage);
  }

  /// 运行一个插件动作（如 PDF 去水印）；收尾消息由插件运行状态给出。
  Future<void> _runPluginTarget(PluginActionTarget target) async {
    final plugins = context.read<PluginService>();
    await plugins.runTarget(target);
    if (!mounted) return;
    final state = plugins.runStateOf(target.plugin.id);
    if (state.lastError != null) {
      _setStatus(state.lastError!);
    } else if (state.lastResult != null) {
      _setStatus(formatPluginResultSummary(state.lastResult!));
    }
  }

  /// 插件动作的内联进度 / 输出目录区（运行中显示进度，结束后显示输出入口）。
  Widget _pluginResultArea(
    PluginService plugins,
    DropHubService hub,
    PluginActionTarget target,
  ) {
    final colors = FyColors.of(context);
    final state = plugins.runStateOf(target.plugin.id);
    final children = <Widget>[];
    if (state.running && state.progress != null) {
      children
        ..add(
          Text(
            '${target.action.title}：${state.progress!.current}/${state.progress!.total} '
            '${state.progress!.fileName}',
            style: FyType.mono(11, color: colors.ink),
          ),
        )
        ..add(const SizedBox(height: 4))
        ..add(
          Text(
            state.progress!.message,
            style: FyType.text(11, color: colors.ink2),
          ),
        );
    } else if (!state.running &&
        state.lastResult != null &&
        state.lastResult!.outputs.isNotEmpty) {
      // 去重并保序；多目录时按钮文案带目录名区分（尾名相撞再带上父目录，
      // 例如两个输入各自默认输出到 cleaned/），避免一排同名按钮。
      final outputs = <String>{};
      for (final dir in state.lastResult!.outputs) {
        outputs.add(dir);
      }
      List<String> segmentsOf(String dir) => dir
          .replaceAll('\\', '/')
          .split('/')
          .where((s) => s.isNotEmpty)
          .toList();
      String buttonLabel(String dir) {
        if (outputs.length == 1) return '打开输出目录';
        final parts = segmentsOf(dir);
        if (parts.isEmpty) return '打开 $dir';
        final last = parts.last;
        final clashes =
            outputs.where((other) {
              final p = segmentsOf(other);
              return p.isNotEmpty && p.last == last;
            }).length >
            1;
        if (clashes && parts.length >= 2) {
          return '打开 ${parts[parts.length - 2]}/$last';
        }
        return '打开 $last';
      }

      children.add(
        Wrap(
          spacing: 8,
          children: [
            for (final dir in outputs)
              FyButton(
                buttonLabel(dir),
                kind: FyButtonKind.ghost,
                icon: Icons.folder_open_outlined,
                onPressed: () => hub.openInExplorer(dir),
              ),
          ],
        ),
      );
    }
    if (children.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: FyPanel(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = FyColors.of(context);
    final hub = context.watch<DropHubService>();
    final plugins = context.watch<PluginService>();
    final stash = hub.stash;
    // 中转站里能被插件动作接住的条目（PDF、文件夹或其它被声明接受的类型）。
    final stashedPaths = stash.map((e) => e.path).toList();
    final targets = plugins.targetsForPaths(stashedPaths);
    final actionablePaths = stash
        .where((e) => e.isPdf || e.isDirectory)
        .map((e) => e.path)
        .toList();
    final stats = TextMicroTools.analyze(_textController.text);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            FyButton(
              '返回工具箱',
              kind: FyButtonKind.ghost,
              icon: Icons.arrow_back,
              onPressed: widget.onBack,
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: FyEyebrow('drop hub // 中转站 · 插件工具 · 急救箱 · 文本微工具'),
            ),
          ],
        ),
        if (_statusMessage != null) ...[
          const SizedBox(height: 10),
          FyPanel(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              _statusMessage!,
              style: FyType.text(12, color: colors.accentInk),
            ),
          ),
        ],
        const SizedBox(height: 12),
        FySection(
          en: 'drop shelf',
          cn: '文件中转站（直接拖文件到窗口即可暂存）',
          first: true,
          children: [
            if (stash.isEmpty)
              FyPanel(
                child: Text(
                  '中转站暂无文件。把单个/多个文件、图片、PDF 或文件夹直接拖到飞扬娘身上或此窗口即可暂存，再从下方拖出到微信/浏览器/IDE。',
                  style: FyType.text(12, color: colors.ink2),
                ),
              )
            else ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FyButton(
                    '全部拖出 (${stash.length})',
                    icon: Icons.open_with,
                    onPressed: () async {
                      final status = await hub.startDragOut(
                        stash.map((e) => e.path).toList(),
                      );
                      _setStatus(switch (status) {
                        'dropped' => '已拖出到目标应用',
                        'cancelled' => '已取消拖出',
                        _ => '拖出未完成（请按住鼠标左键拖动后释放）',
                      });
                    },
                  ),
                  for (final target in targets) ...[
                    FyButton(
                      '${target.action.title} (${target.inputs.length})',
                      kind: FyButtonKind.ghost,
                      icon: Icons.auto_fix_high_outlined,
                      busy: plugins.runStateOf(target.plugin.id).running,
                      onPressed: plugins.runStateOf(target.plugin.id).running
                          ? null
                          : () => _runPluginTarget(target),
                    ),
                    if (plugins.runStateOf(target.plugin.id).running)
                      FyButton(
                        '取消',
                        kind: FyButtonKind.danger,
                        icon: Icons.stop_circle_outlined,
                        onPressed: () => plugins.cancelRun(target.plugin.id),
                      ),
                  ],
                  if (actionablePaths.isNotEmpty && targets.isEmpty)
                    FyMono(
                      '安装「PDF 去扫描水印」等插件后可在此处理这些文件（工具箱 → 插件管理）。',
                      size: 10,
                      color: colors.dim,
                    ),
                  FyButton(
                    '清空中转站',
                    kind: FyButtonKind.danger,
                    icon: Icons.delete_sweep_outlined,
                    onPressed: () {
                      hub.clearStash();
                      setState(() {
                        _inspectingPath = null;
                        _lockingProcesses = const [];
                      });
                    },
                  ),
                ],
              ),
              for (final target in targets) _pluginResultArea(plugins, hub, target),
              const SizedBox(height: 10),
              for (var i = 0; i < stash.length; i++) ...[
                _stashTile(context, hub, stash[i], i),
                if (i + 1 < stash.length) const SizedBox(height: 8),
              ],
            ],
          ],
        ),
        if (_inspectingPath != null) ...[
          const SizedBox(height: 14),
          FySection(
            en: 'file unlock',
            cn: '文件占用检测',
            children: [
              FyPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _inspectingPath!,
                      style: FyType.mono(11, color: colors.ink2),
                    ),
                    const SizedBox(height: 8),
                    if (_checkingLocks)
                      Text(
                        '正在检测占用进程…',
                        style: FyType.text(12, color: colors.ink2),
                      )
                    else if (_lockingProcesses.isEmpty)
                      Text(
                        '未检测到常规用户进程占用。若仍无法删除，可能是系统/高权限进程占用。',
                        style: FyType.text(12, color: colors.ink2),
                      )
                    else
                      for (final proc in _lockingProcesses)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${proc.name} (PID: ${proc.pid})'
                                  '${proc.isCritical ? ' [系统关键]' : proc.isExplorer ? ' [资源管理器]' : ''}',
                                  style: FyType.mono(12, color: colors.ink),
                                ),
                              ),
                              FyButton(
                                '结束进程',
                                kind: FyButtonKind.danger,
                                onPressed: proc.isCritical
                                    ? null
                                    : () async {
                                        final ok = await hub.terminateProcess(
                                          proc.pid,
                                        );
                                        _setStatus(
                                          ok
                                              ? '已结束进程 ${proc.name}'
                                              : '结束失败（可能需要管理员权限）',
                                        );
                                        if (ok && _inspectingPath != null) {
                                          await _inspectLocks(
                                            _inspectingPath!,
                                            hub,
                                          );
                                        }
                                      },
                              ),
                            ],
                          ),
                        ),
                    if (!_checkingLocks && _inspectingPath != null) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          FyButton(
                            '刷新占用',
                            kind: FyButtonKind.ghost,
                            onPressed: () =>
                                _inspectLocks(_inspectingPath!, hub),
                          ),
                          FyButton(
                            '计划重启后删除',
                            kind: FyButtonKind.danger,
                            onPressed: () => _scheduleDeleteOnReboot(
                              context,
                              hub,
                              _inspectingPath!,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        FySection(
          en: 'text tools',
          cn: '纯文本与编码快捷工具',
          children: [
            FyFieldBox(
              child: TextField(
                controller: _textController,
                maxLines: 4,
                onChanged: (_) => setState(() {}),
                style: FyType.mono(12, color: colors.ink),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: '粘贴或输入文本、JSON、时间戳、URL…',
                  hintStyle: FyType.text(12, color: colors.dim),
                ),
              ),
            ),
            const SizedBox(height: 8),
            FyPanel(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: FyKV(
                '字数统计',
                null,
                last: true,
                child: Text(
                  '总字符 ${stats.totalChars} · 净字符 ${stats.nonWhitespaceChars} · '
                  '中文 ${stats.chineseChars} · 英文词 ${stats.englishWords} · ${stats.lines} 行',
                  style: FyType.mono(11, color: colors.ink2),
                  textAlign: TextAlign.right,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FyButton(
                  '读取剪贴板',
                  icon: Icons.content_paste,
                  onPressed: _pasteFromClipboard,
                ),
                FyButton(
                  'JSON 格式化',
                  kind: FyButtonKind.ghost,
                  onPressed: () {
                    final res = TextMicroTools.formatJson(_textController.text);
                    if (res.ok) {
                      setState(() => _textController.text = res.output);
                      _copyTextToClipboard(res.output, '格式化 JSON ');
                    } else {
                      _setStatus(res.output);
                    }
                  },
                ),
                FyButton(
                  '时间戳转日期',
                  kind: FyButtonKind.ghost,
                  onPressed: () {
                    final res = TextMicroTools.unixToLocalString(
                      _textController.text,
                    );
                    if (res.ok) {
                      _copyTextToClipboard(res.output, '转换结果 ');
                    } else {
                      _setStatus(res.output);
                    }
                  },
                ),
                FyButton(
                  'URL 解码',
                  kind: FyButtonKind.ghost,
                  onPressed: () {
                    final res = TextMicroTools.urlDecode(_textController.text);
                    if (res.ok) {
                      setState(() => _textController.text = res.output);
                      _copyTextToClipboard(res.output, '解码文本 ');
                    } else {
                      _setStatus(res.output);
                    }
                  },
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _stashTile(
    BuildContext context,
    DropHubService hub,
    DropStashItem item,
    int index,
  ) {
    final colors = FyColors.of(context);
    final badge = item.isDirectory
        ? 'DIR'
        : item.isPdf
        ? 'PDF'
        : item.isImage
        ? 'IMG'
        : 'FILE';

    return FyPanel(
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          Listener(
            onPointerDown: (_) => hub.startDragOut([item.path]),
            child: Tooltip(
              message: '按住拖动到其他应用',
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  border: Border.all(color: colors.rule),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.drag_indicator, size: 14, color: colors.dim),
                    const SizedBox(width: 4),
                    Text(badge, style: FyType.mono(10, color: colors.accentInk)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: FyType.text(13, weight: 600, color: colors.ink),
                ),
                Text(
                  item.path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: FyType.mono(10, color: colors.dim),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FyButton(
            '查占用',
            kind: FyButtonKind.ghost,
            onPressed: () => _inspectLocks(item.path, hub),
          ),
          const SizedBox(width: 6),
          FyButton(
            '粉碎强删',
            kind: FyButtonKind.danger,
            onPressed: () => _confirmForceDelete(context, hub, item),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: '从暂存移除',
            onPressed: () => hub.removeStashAt(index),
            icon: Icon(Icons.close, size: 16, color: colors.dim),
          ),
        ],
      ),
    );
  }
}
