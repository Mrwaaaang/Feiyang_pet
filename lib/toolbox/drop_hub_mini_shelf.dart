import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../fy/fy.dart';
import '../plugins/plugin_registry.dart';
import 'drop_hub_models.dart';
import 'drop_hub_service.dart';

/// Compact side drawer attached beside the desktop pet for quick file staging.
///
/// Designed for both mouse drag-and-drop and Windows touchscreens:
/// - Every interactive button meets a 44x44 logical pixel minimum hit target.
/// - No hover-only controls; actions stay directly visible/tappable.
/// - Dragging the window is isolated to the top grip bar so list scrolling
///   never fights window movement.
class DropHubMiniShelf extends StatefulWidget {
  const DropHubMiniShelf({
    super.key,
    required this.onClose,
    required this.onOpenFullPanel,
    required this.onFeedback,
  });

  final VoidCallback onClose;
  final VoidCallback onOpenFullPanel;
  final ValueChanged<String> onFeedback;

  @override
  State<DropHubMiniShelf> createState() => _DropHubMiniShelfState();
}

class _DropHubMiniShelfState extends State<DropHubMiniShelf> {
  bool _multiSelect = false;
  final Set<String> _selectedPaths = <String>{};

  void _syncSelection(List<DropStashItem> stash) {
    final valid = stash.map((e) => e.path).toSet();
    _selectedPaths.removeWhere((p) => !valid.contains(p));
    if (stash.isEmpty && _multiSelect) {
      _multiSelect = false;
    }
  }

  List<String> _targetPaths(List<DropStashItem> stash) {
    if (_multiSelect && _selectedPaths.isNotEmpty) {
      return stash
          .where((e) => _selectedPaths.contains(e.path) && e.exists)
          .map((e) => e.path)
          .toList();
    }
    return stash.where((e) => e.exists).map((e) => e.path).toList();
  }

  Future<void> _copyAll(DropHubService hub, List<DropStashItem> stash) async {
    final targets = _targetPaths(stash);
    if (targets.isEmpty) {
      widget.onFeedback('没有可复制的本地文件');
      return;
    }
    final ok = await hub.copyFilesToClipboard(targets);
    widget.onFeedback(ok ? '已复制 ${targets.length} 个文件，去目标应用粘贴即可~' : '复制失败');
  }

  Future<void> _dragOutItems(
    DropHubService hub,
    List<String> targets, {
    String? singleLabel,
  }) async {
    if (targets.isEmpty) {
      widget.onFeedback('没有可拖出的本地文件');
      return;
    }
    final status = await hub.startDragOut(targets);
    widget.onFeedback(switch (status) {
      'dropped' => singleLabel != null
          ? '已拖出复制：$singleLabel'
          : '已拖出复制 ${targets.length} 个文件~',
      'cancelled' => '已取消拖出（触屏也可点复制后粘贴）',
      _ => '请按住手柄拖动到目标应用（触屏推荐点复制按钮）',
    });
  }

  Future<void> _pasteFiles(DropHubService hub) async {
    final count = await hub.pasteFilesFromClipboard();
    widget.onFeedback(count > 0 ? '已从剪贴板加入 $count 个文件' : '剪贴板里没有文件');
  }

  Future<void> _pickFiles(DropHubService hub) async {
    final count = await hub.pickAndAddFiles();
    if (count > 0) {
      widget.onFeedback('已添加 $count 个文件到中转站');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = FyColors.of(context);
    final hub = context.watch<DropHubService>();
    final plugins = context.watch<PluginService>();
    final stash = hub.stash;
    _syncSelection(stash);

    final isDragging = hub.isDraggingOver;
    final draggingCount = hub.draggingFileCount;

    return Container(
      decoration: BoxDecoration(
        color: colors.panel,
        border: Border.all(
          color: isDragging ? colors.accent : colors.rule,
          width: isDragging ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top grip bar: the only area that drags the whole window.
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) {
              widget.onFeedback('临时移动中转站，收起后回到原位');
              windowManager.startDragging();
            },
            child: Container(
              height: 44,
              padding: const EdgeInsets.only(left: 10, right: 2),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: colors.rule)),
              ),
              child: Row(
                children: [
                  Icon(Icons.drag_indicator, size: 16, color: colors.dim),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '// SHELF · ${stash.length}',
                      style: FyType.mono(
                        10,
                        color: isDragging ? colors.accentInk : colors.ink,
                        spacing: 0.8,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  _TouchIconButton(
                    icon: Icons.open_in_full,
                    tooltip: '打开完整面板',
                    color: colors.dim,
                    onTap: widget.onOpenFullPanel,
                  ),
                  _TouchIconButton(
                    icon: Icons.close,
                    tooltip: '收起中转站',
                    color: colors.dim,
                    onTap: widget.onClose,
                  ),
                ],
              ),
            ),
          ),

          // Quick touch-friendly intake bar.
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.rule)),
            ),
            child: Row(
              children: [
                // 给「添加」按钮一个有上界的宽度约束：它内部 Row 含 Flexible 文本，
                // 若作为 Row 的非 flex 子级拿到无界宽度，debug 断言「flex 子级
                // 遇到无界宽度」会抛错中断整个抽屉帧；maxWidth 让它照旧收缩换行。
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 64),
                  child: _ShelfActionButton(
                    icon: Icons.add,
                    label: '添加',
                    onTap: () => _pickFiles(hub),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _ShelfActionButton(
                    icon: Icons.content_paste,
                    label: '添加剪贴板中的项目',
                    onTap: () => _pasteFiles(hub),
                  ),
                ),
                if (stash.isNotEmpty) ...[
                  const SizedBox(width: 2),
                  _TouchIconButton(
                    icon: Icons.delete_sweep_outlined,
                    tooltip: '清空',
                    color: colors.dim,
                    onTap: () {
                      hub.clearStash();
                      widget.onFeedback('已清空中转站');
                    },
                  ),
                ],
              ],
            ),
          ),

          // Multi-select visual guide & batch drag handle.
          if (_multiSelect && stash.isNotEmpty)
            _selectedPaths.isNotEmpty
                ? Tooltip(
                    message: '按住不放将选中项目一起拖出（复制）',
                    child: MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onPanStart: (_) => _dragOutItems(
                          hub,
                          _targetPaths(stash),
                        ),
                        child: Container(
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: colors.accent.withValues(alpha: 0.14),
                            border: Border(
                              bottom: BorderSide(color: colors.accent),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.drag_indicator,
                                size: 16,
                                color: colors.accentInk,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '已选 ${_selectedPaths.length} 项 · 按住此处一起拖出',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: FyType.mono(
                                    10,
                                    color: colors.accentInk,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.open_with,
                                size: 14,
                                color: colors.accentInk,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                : Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: colors.panel,
                      border: Border(bottom: BorderSide(color: colors.rule)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.touch_app_outlined,
                          size: 14,
                          color: colors.dim,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '勾选要一起拖出或复制的项目',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: FyType.mono(10, color: colors.dim),
                          ),
                        ),
                      ],
                    ),
                  ),

          // Body: drag-over guide or scrollable file cards.
          Expanded(
            child: isDragging
                ? Container(
                    margin: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colors.accent.withValues(alpha: 0.12),
                      border: Border.all(color: colors.accent, width: 1.5),
                    ),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.file_copy_outlined,
                              size: 28,
                              color: colors.accentInk,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              draggingCount > 0
                                  ? '松手暂存 $draggingCount 个文件'
                                  : '松手即可暂存文件',
                              style: FyType.disp(
                                14,
                                weight: 700,
                                color: colors.ink,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : stash.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.inbox_outlined,
                                size: 26,
                                color: colors.dim,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '拖文件到飞扬娘身上\n或点上方「添加 / 添加剪贴板中的项目」',
                                style: FyType.text(
                                  12,
                                  color: colors.ink2,
                                  height: 1.4,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        itemCount: stash.length,
                        itemBuilder: (context, index) {
                          final item = stash[index];
                          final exists = item.exists;
                          final selected = _selectedPaths.contains(item.path);
                          return Dismissible(
                            key: ValueKey('shelf_${item.path}'),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 14),
                              color: colors.danger,
                              child: Icon(
                                Icons.delete_outline,
                                color: colors.onAccent,
                                size: 18,
                              ),
                            ),
                            onDismissed: (_) => hub.removePaths([item.path]),
                            child: InkWell(
                              onTap: _multiSelect
                                  ? () => setState(() {
                                        if (selected) {
                                          _selectedPaths.remove(item.path);
                                        } else {
                                          _selectedPaths.add(item.path);
                                        }
                                      })
                                  : (item.isPdf
                                        ? widget.onOpenFullPanel
                                        : null),
                              child: Container(
                                constraints: const BoxConstraints(minHeight: 52),
                                padding: const EdgeInsets.only(
                                  left: 2,
                                  right: 2,
                                  top: 4,
                                  bottom: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? colors.accent.withValues(alpha: 0.14)
                                      : null,
                                  border: Border(
                                    bottom: BorderSide(
                                      color: colors.rule.withValues(alpha: 0.6),
                                    ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    if (exists && !_multiSelect)
                                      Tooltip(
                                        message: '按住拖出到其他应用（复制）',
                                        child: MouseRegion(
                                          cursor: SystemMouseCursors.grab,
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onPanStart: (_) => _dragOutItems(
                                              hub,
                                              [item.path],
                                              singleLabel: item.name,
                                            ),
                                            child: SizedBox(
                                              width: 32,
                                              height: 44,
                                              child: Icon(
                                                Icons.drag_indicator,
                                                size: 18,
                                                color: colors.dim,
                                              ),
                                            ),
                                          ),
                                        ),
                                      )
                                    else if (_multiSelect)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                        ),
                                        child: Icon(
                                          selected
                                              ? Icons.check_box
                                              : Icons.check_box_outline_blank,
                                          size: 18,
                                          color: selected
                                              ? colors.accentInk
                                              : colors.dim,
                                        ),
                                      )
                                    else
                                      const SizedBox(width: 10),
                                    Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: Icon(
                                        item.isDirectory
                                            ? Icons.folder_outlined
                                            : item.isPdf
                                                ? Icons.picture_as_pdf_outlined
                                                : item.isImage
                                                    ? Icons.image_outlined
                                                    : Icons
                                                        .insert_drive_file_outlined,
                                        size: 18,
                                        color: exists
                                            ? colors.ink2
                                            : colors.dim,
                                      ),
                                    ),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            item.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: FyType.text(
                                              12,
                                              color: exists
                                                  ? colors.ink
                                                  : colors.dim,
                                            ),
                                          ),
                                          if (exists && item.isPdf) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              // 只有装了能处理 PDF 的插件才提示去水印，否则只标出文件类型。
                                              plugins
                                                      .targetsForPaths([item.path])
                                                      .isNotEmpty
                                                  ? 'PDF · 点击可去水印'
                                                  : 'PDF 文件',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: FyType.mono(
                                                9,
                                                color: colors.dim,
                                              ),
                                            ),
                                          ] else if (!exists) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              '原文件已移动或删除',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: FyType.mono(
                                                9,
                                                color: colors.danger,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    if (exists)
                                      _TouchIconButton(
                                        icon: Icons.copy_outlined,
                                        tooltip: '复制此文件',
                                        color: colors.ink2,
                                        onTap: () async {
                                          final ok = await hub
                                              .copyFilesToClipboard([item.path]);
                                          widget.onFeedback(
                                            ok ? '已复制 ${item.name}' : '复制失败',
                                          );
                                        },
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),

          // Bottom action bar: copy to clipboard + multi-select toggle.
          if (stash.isNotEmpty)
            Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: colors.rule)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _ShelfActionButton(
                      icon: Icons.copy_all_outlined,
                      label: _multiSelect && _selectedPaths.isNotEmpty
                          ? '复制(${_selectedPaths.length})'
                          : '全部复制',
                      emphasized: true,
                      onTap: () => _copyAll(hub, stash),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _ShelfActionButton(
                      icon: _multiSelect
                          ? Icons.close
                          : Icons.check_box_outline_blank,
                      label: _multiSelect ? '取消多选' : '多选',
                      onTap: () => setState(() {
                        _multiSelect = !_multiSelect;
                        if (!_multiSelect) _selectedPaths.clear();
                      }),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _TouchIconButton extends StatelessWidget {
  const _TouchIconButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, size: 18, color: color),
        ),
      ),
    );
  }
}

class _ShelfActionButton extends StatelessWidget {
  const _ShelfActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.emphasized = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final colors = FyColors.of(context);
    return InkWell(
      onTap: onTap,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: emphasized ? colors.accent : Colors.transparent,
          border: Border.all(
            color: emphasized ? colors.accent : colors.rule,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 14,
              color: emphasized ? colors.onAccent : colors.ink,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: FyType.mono(
                  10,
                  color: emphasized ? colors.onAccent : colors.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
