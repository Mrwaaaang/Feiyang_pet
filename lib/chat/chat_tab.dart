import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../fy/fy.dart';
import '../providers/config_provider.dart';
import '../update/update_center.dart';
import '../update/update_models.dart';
import 'chat_center.dart';
import 'chat_service.dart';
import 'image_converter.dart';

/// 聊天页：聊天模型包管理与本地多模态对话（Gemma 4 E4B / Gemma 3 1B）。
class ChatTab extends StatefulWidget {
  const ChatTab({super.key});

  @override
  State<ChatTab> createState() => _ChatTabState();
}

class _ChatTabState extends State<ChatTab> {
  static const _doubleEnterWindow = Duration(milliseconds: 500);
  final TextEditingController _input = TextEditingController();
  String? _pendingImagePath;
  String? _notice;
  bool _picking = false;
  String _lastInputText = '';
  DateTime? _lastEnterAt;
  int? _lastEnterCursor;
  bool _suppressInputTracking = false;

  @override
  void initState() {
    super.initState();
    _input.addListener(_onInputChanged);
  }

  @override
  void dispose() {
    _input.removeListener(_onInputChanged);
    _input.dispose();
    super.dispose();
  }

  void _onInputChanged() {
    if (!mounted || _suppressInputTracking) return;
    final value = _input.value;
    final text = value.text;
    final selection = value.selection;
    final previous = _lastInputText;
    if (!selection.isValid || !selection.isCollapsed) {
      _clearEnterTracking();
      _lastInputText = text;
      setState(() {});
      return;
    }
    final cursor = selection.baseOffset;
    final insertedNewline =
        text.length == previous.length + 1 &&
        cursor > 0 &&
        cursor <= text.length &&
        text[cursor - 1] == '\n' &&
        text.substring(0, cursor - 1) + text.substring(cursor) == previous;
    if (!insertedNewline) {
      _clearEnterTracking();
      _lastInputText = text;
      setState(() {});
      return;
    }

    final now = DateTime.now();
    final lastAt = _lastEnterAt;
    final lastCursor = _lastEnterCursor;
    final isSecondEnter =
        lastAt != null &&
        lastCursor != null &&
        now.difference(lastAt) <= _doubleEnterWindow &&
        cursor - 1 == lastCursor;
    if (isSecondEnter) {
      final chat = context.read<ChatCenter>();
      final withoutNewlines =
          text.substring(0, cursor - 2) + text.substring(cursor);
      final canSend =
          chat.enginePhase == ChatEnginePhase.ready &&
          !chat.generating &&
          (withoutNewlines.trim().isNotEmpty || _pendingImagePath != null);
      if (canSend) {
        // 连按两次 Enter：移除这两次换行，恢复成发送前的输入内容再发送。
        _clearEnterTracking();
        _suppressInputTracking = true;
        _input.value = TextEditingValue(
          text: withoutNewlines,
          selection: TextSelection.collapsed(offset: cursor - 2),
        );
        _suppressInputTracking = false;
        _lastInputText = withoutNewlines;
        scheduleMicrotask(() {
          if (mounted) unawaited(_send(chat));
        });
        setState(() {});
        return;
      }
    }
    _lastEnterAt = now;
    _lastEnterCursor = cursor;
    _lastInputText = text;
    setState(() {});
  }

  void _clearEnterTracking() {
    _lastEnterAt = null;
    _lastEnterCursor = null;
  }

  @override
  Widget build(BuildContext context) {
    final updates = context.watch<UpdateCenter>();
    final chat = context.watch<ChatCenter>();
    final config = context.watch<ConfigProvider>();
    final colors = FyColors.of(context);
    final height = (MediaQuery.sizeOf(context).height - 190)
        .clamp(430.0, 620.0)
        .toDouble();
    final packs = updates.dlcCatalog?.chatPacks ?? const <DlcPack>[];
    final ready =
        chat.enginePhase == ChatEnginePhase.ready &&
        chat.selectedPack != null &&
        packs.any((pack) => pack.id == chat.selectedPackId);
    // 生成中仍可先输入下一条；发送按钮与双回车发送只在非生成中生效。
    final canType = ready;
    final canSend =
        canType &&
        !chat.generating &&
        (_input.text.trim().isNotEmpty || _pendingImagePath != null);
    final headerButtons = Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        FyButton(
          config.chatWebSearch ? '联网搜索：开' : '联网搜索：关',
          kind: FyButtonKind.ghost,
          icon: Icons.travel_explore,
          onPressed: chat.generating
              ? null
              : () => config.setChatWebSearch(!config.chatWebSearch),
        ),
        FyButton(
          config.chatPreferVulkan ? 'Vulkan：自动' : 'Vulkan：关',
          kind: FyButtonKind.ghost,
          icon: Icons.memory,
          onPressed:
              chat.generating || chat.enginePhase == ChatEnginePhase.starting
              ? null
              : () => _toggleAcceleration(config, chat),
        ),
        FyButton(
          '自定义性格',
          kind: FyButtonKind.ghost,
          icon: Icons.tune,
          onPressed: chat.generating
              ? null
              : () => _editPersonality(context, config),
        ),
        if (updates.dlcCatalog != null)
          FyButton(
            '刷新模型列表',
            kind: FyButtonKind.ghost,
            icon: Icons.refresh,
            busy: updates.loadingDlcCatalog,
            onPressed: updates.loadingDlcCatalog || chat.generating
                ? null
                : () => _fetchCatalog(updates),
          ),
      ],
    );

    return SizedBox(
      height: height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final title = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '本地聊天小模型',
                    style: FyType.disp(17, weight: 700, color: colors.ink),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '性格：${config.chatPersonality}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: FyType.text(10.5, color: colors.ink2),
                  ),
                ],
              );
              if (constraints.maxWidth < 840) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [title, const SizedBox(height: 6), headerButtons],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: title),
                  const SizedBox(width: 8),
                  headerButtons,
                ],
              );
            },
          ),
          const SizedBox(height: 2),
          FyMono(
            '${updates.serverUrl} · 模型本机运行 · 联网搜索仅发送查询词，对话不上传',
            size: 9,
          ),
          if (chat.searching || chat.searchNotice != null) ...[
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (chat.searching) ...[
                  const SizedBox(
                    width: 11,
                    height: 11,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 6),
                ] else
                  Icon(
                    Icons.travel_explore,
                    size: 13,
                    color: chat.searchNotice != null &&
                            (chat.searchNotice!.contains('失败') ||
                                chat.searchNotice!.contains('不可用') ||
                                chat.searchNotice!.contains('未找到') ||
                                chat.searchNotice!.contains('超时'))
                        ? colors.danger
                        : colors.accentInk,
                  ),
                if (!chat.searching) const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    chat.searchNotice ?? '正在联网搜索…',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: FyType.text(
                      10.5,
                      color: chat.searchNotice != null &&
                              (chat.searchNotice!.contains('失败') ||
                                  chat.searchNotice!.contains('不可用') ||
                                  chat.searchNotice!.contains('未找到') ||
                                  chat.searchNotice!.contains('超时'))
                          ? colors.danger
                          : colors.ink2,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          if (updates.dlcCatalog == null || packs.isEmpty)
            Expanded(child: _catalogEmpty(updates, chat, colors))
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < packs.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: _modelCard(updates, chat, packs[i], colors)),
                ],
              ],
            ),
            if (chat.engineMessage != null &&
                (chat.enginePhase != ChatEnginePhase.ready ||
                    chat.enginePhase == ChatEnginePhase.error))
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (chat.enginePhase == ChatEnginePhase.starting) ...[
                      SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colors.accent,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        chat.engineMessage!,
                        style: FyType.text(
                          11,
                          color: chat.enginePhase == ChatEnginePhase.error
                              ? colors.danger
                              : colors.ink2,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Expanded(child: _conversation(chat, colors)),
            if (_notice != null) ...[
              const SizedBox(height: 6),
              Text(
                _notice!,
                style: FyType.text(11, color: colors.danger, height: 1.4),
              ),
            ],
            if (_pendingImagePath != null) ...[
              const SizedBox(height: 6),
              _pendingImage(colors),
            ],
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FyButton(
                  '图片',
                  kind: FyButtonKind.ghost,
                  icon: Icons.image_outlined,
                  onPressed: canType && chat.supportsVision && !_picking
                      ? _pickImage
                      : null,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: FyField(
                    controller: _input,
                    hint: ready
                        ? (chat.generating
                              ? '正在生成回复，可以先输入下一条…'
                              : '问飞扬娘一个问题…（Enter 换行，连按两次 Enter 发送）')
                        : '请先在下方加载一个聊天模型',
                    minLines: 2,
                    maxLines: 6,
                    enabled: canType,
                  ),
                ),
                const SizedBox(width: 6),
                FyButton(
                  chat.generating ? '生成中' : '发送',
                  icon: Icons.send,
                  busy: chat.generating,
                  onPressed: canSend ? () => _send(chat) : null,
                ),
              ],
            ),
            if (chat.enginePhase == ChatEnginePhase.ready) ...[
              const SizedBox(height: 4),
              if (chat.engineMessage != null)
                FyMono(chat.engineMessage!, size: 9, color: colors.accentInk),
              if (!chat.supportsVision)
                const FyMono('当前模型官方仅支持文本；要发送图片请切换到 Gemma 4 E4B。', size: 9),
            ],
          ],
        ],
      ),
    );
  }

  Widget _catalogEmpty(UpdateCenter updates, ChatCenter chat, FyColors colors) {
    final loading = updates.loadingDlcCatalog;
    final message = updates.dlcMessage;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.forum_outlined, size: 38, color: colors.dim),
            const SizedBox(height: 10),
            Text(
              updates.dlcCatalog == null ? '从更新服务器获取聊天模型' : '服务器目录里还没有聊天模型包',
              style: FyType.text(13, weight: 600, color: colors.ink),
            ),
            const SizedBox(height: 6),
            Text(
              updates.dlcCatalog == null
                  ? '模型和推理运行时作为签名 DLC 提供，下载后在本机运行；'
                        'Gemma 4 E4B 支持图片，Gemma 3 1B 轻量且仅支持文本。'
                  : '请刷新模型列表，或更新更新服务器里的聊天模型目录。',
              textAlign: TextAlign.center,
              style: FyType.text(11, color: colors.ink2, height: 1.45),
            ),
            const SizedBox(height: 12),
            FyButton(
              '获取模型列表',
              icon: Icons.cloud_download_outlined,
              busy: loading,
              onPressed: loading || chat.generating
                  ? null
                  : () => _fetchCatalog(updates),
            ),
            if (message != null) ...[
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: FyType.text(11, color: colors.warn, height: 1.4),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _modelCard(
    UpdateCenter updates,
    ChatCenter chat,
    DlcPack pack,
    FyColors colors,
  ) {
    final spec = pack.chat;
    if (spec == null) return const SizedBox.shrink();
    final installed = updates.isPackInstalled(pack.id);
    final current = updates.isPackCurrent(pack);
    final installedInfo = updates.installedPackById(pack.id);
    final outdated = installed && !current;
    final hasVulkan = spec.runtimes.any(
      (runtime) => runtime.backend == 'vulkan',
    );
    final task = updates.dlcTask(pack.id);
    final downloading = task.phase == DlcTaskPhase.downloading;
    final installing = task.phase == DlcTaskPhase.installing;
    final busy = downloading || installing;
    final isSelected = chat.isSelected(pack.id);
    final ready =
        chat.enginePhase == ChatEnginePhase.ready && isSelected && current;
    final loading = chat.enginePhase == ChatEnginePhase.starting && isSelected;
    final percent = (task.progress * 100).round().clamp(0, 100);
    final anyModelStarting = chat.enginePhase == ChatEnginePhase.starting;
    final blocked = chat.generating || anyModelStarting;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ready ? colors.accent.withValues(alpha: 0.07) : colors.panel,
        border: Border.all(
          color: ready ? colors.accent : colors.rule,
          width: ready ? 1.4 : 1,
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  pack.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: FyType.text(13.5, weight: 600, color: colors.ink),
                ),
              ),
              const SizedBox(width: 6),
              FyTag(
                spec.supportsVision ? '多模态' : '仅文本',
                tone: spec.supportsVision ? FyTone.accent : FyTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: 4),
          FyMono(
            '${spec.quantization} · ${spec.contextLength} 上下文 · ${formatBytes(pack.size)}'
            '${hasVulkan ? ' · Vulkan' : ''}',
            size: 9,
          ),
          const SizedBox(height: 2),
          Text(
            spec.supportsVision
                ? '图片 + 文字对话，需要较充足内存；首次加载稍慢。'
                : '轻量纯文本模型，不支持图片输入；加载快、占用低。',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: FyType.text(10.5, color: colors.ink2, height: 1.35),
          ),
          if (busy) ...[
            const SizedBox(height: 7),
            FyProgress(value: installing ? null : task.progress),
            const SizedBox(height: 3),
            FyMono(installing ? '正在校验并解压模型与运行时…' : '正在下载：$percent%', size: 9),
          ] else if (task.phase == DlcTaskPhase.error &&
              task.message != null) ...[
            const SizedBox(height: 6),
            Tooltip(
              message: task.message!,
              child: Text(
                task.message!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: FyType.text(10.5, color: colors.danger, height: 1.35),
              ),
            ),
          ] else if (outdated) ...[
            const SizedBox(height: 5),
            FyMono(
              '已安装旧版 ${installedInfo?.pack.version ?? ''}，可更新到 ${pack.version}。',
              size: 9,
              color: colors.warn,
            ),
          ] else if (current) ...[
            const SizedBox(height: 5),
            FyMono(
              ready ? '当前正在使用' : '已下载到本机 DLC 目录',
              size: 9,
              color: ready ? colors.accentInk : colors.dim,
            ),
          ],
          const SizedBox(height: 7),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (!busy && !current)
                FyButton(
                  outdated
                      ? '更新并加载'
                      : task.phase == DlcTaskPhase.error
                      ? '重试下载'
                      : '下载并加载',
                  kind: FyButtonKind.ghost,
                  icon: Icons.download,
                  onPressed: blocked
                      ? null
                      : () => _downloadAndLoad(updates, chat, pack),
                ),
              if (!busy && current && !ready)
                FyButton(
                  loading ? '加载中' : '加载',
                  icon: Icons.play_arrow,
                  busy: loading,
                  onPressed: blocked || loading
                      ? null
                      : () => _loadModel(chat, pack),
                ),
              if (!busy && ready)
                FyButton(
                  '停止模型',
                  kind: FyButtonKind.ghost,
                  icon: Icons.stop_circle_outlined,
                  onPressed: chat.generating ? null : () => chat.stopModel(),
                ),
              if (!busy && installed && !ready && !loading && !anyModelStarting)
                FyButton(
                  '卸载',
                  kind: FyButtonKind.danger,
                  icon: Icons.delete_outline,
                  onPressed: chat.generating
                      ? null
                      : () => _confirmRemovePack(updates, chat, pack),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _conversation(ChatCenter chat, FyColors colors) {
    final messages = chat.messages;
    final isEmpty =
        messages.isEmpty && !chat.generating && chat.generationError == null;
    // 收到第一段正文后直接显示正在增长的回答气泡，不再同时占用一行“思考中”。
    final hasPartialReply = messages.isNotEmpty && !messages.last.fromUser;
    return FyPanel(
      padding: EdgeInsets.zero,
      child: isEmpty
          ? _emptyConversation(chat, colors)
          : ListView(
              reverse: true,
              padding: const EdgeInsets.all(14),
              children: [
                if (chat.generating && !hasPartialReply)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colors.accent,
                          ),
                        ),
                        const SizedBox(width: 7),
                        FyMono('飞扬娘正在思考…', size: 10.5),
                      ],
                    ),
                  ),
                if (chat.generationError != null)
                  _bubbleShell(
                    colors,
                    alignEnd: false,
                    isError: true,
                    child: Text(
                      chat.generationError!,
                      style: FyType.text(
                        12.5,
                        color: colors.danger,
                        height: 1.45,
                      ),
                    ),
                  ),
                for (final message in messages.reversed)
                  _bubble(colors, message),
              ],
            ),
    );
  }

  Widget _emptyConversation(ChatCenter chat, FyColors colors) {
    final ready = chat.enginePhase == ChatEnginePhase.ready;
    return LayoutBuilder(
      builder: (context, constraints) {
        final minHeight = (constraints.maxHeight - 16).clamp(
          0.0,
          double.infinity,
        );
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    ready ? Icons.chat_bubble_outline : Icons.memory_outlined,
                    size: 32,
                    color: colors.dim,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    ready ? '和飞扬娘聊聊天吧' : '先选择一个模型并加载',
                    style: FyType.text(13.5, weight: 600, color: colors.ink),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    ready
                        ? (chat.supportsVision
                              ? '可以输入文字，也可以点左下角「图片」让它看图回答。回答仅来自本机模型，不保证完全准确。'
                              : '当前是轻量纯文本模型。想看图对话，请切换 Gemma 4 E4B。')
                        : '模型包从更新服务器按需下载；Gemma 4 E4B 支持图片，Gemma 3 1B 仅支持文本。',
                    textAlign: TextAlign.center,
                    style: FyType.text(11, color: colors.ink2, height: 1.45),
                  ),
                  if (ready) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: [
                        FyButton(
                          '介绍一下你自己',
                          kind: FyButtonKind.ghost,
                          onPressed: chat.generating
                              ? null
                              : () => _fillSuggestion('用三句话介绍一下你自己吧。'),
                        ),
                        FyButton(
                          '帮我安排专注时间',
                          kind: FyButtonKind.ghost,
                          onPressed: chat.generating
                              ? null
                              : () => _fillSuggestion(
                                  '给我一个 90 分钟的学习计划，中间安排短暂休息。',
                                ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _fillSuggestion(String text) {
    _input.text = text;
    _input.selection = TextSelection.collapsed(offset: text.length);
  }

  Widget _bubble(FyColors colors, ChatMessage message) {
    return _bubbleShell(
      colors,
      alignEnd: message.fromUser,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (message.imagePath != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.file(
                File(message.imagePath!),
                width: 240,
                height: 140,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  width: 220,
                  height: 72,
                  color: colors.panel2,
                  alignment: Alignment.center,
                  child: FyMono('图片无法预览', size: 10),
                ),
              ),
            ),
            if (message.text.isNotEmpty) const SizedBox(height: 6),
          ],
          if (message.text.isNotEmpty)
            Text(
              message.text,
              style: FyType.text(13, color: colors.ink, height: 1.5),
            ),
          if (message.meta != null) ...[
            const SizedBox(height: 4),
            FyMono(message.meta!, size: 9),
          ],
        ],
      ),
    );
  }

  Widget _bubbleShell(
    FyColors colors, {
    required bool alignEnd,
    required Widget child,
    bool isError = false,
  }) {
    return Align(
      alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        constraints: const BoxConstraints(maxWidth: 540),
        decoration: BoxDecoration(
          color: isError
              ? colors.danger.withValues(alpha: 0.08)
              : alignEnd
              ? colors.accent.withValues(alpha: 0.13)
              : colors.panel2,
          border: Border.all(
            color: isError
                ? colors.danger.withValues(alpha: 0.35)
                : alignEnd
                ? colors.accent.withValues(alpha: 0.26)
                : colors.rule,
          ),
          borderRadius: BorderRadius.circular(10),
        ),
        child: child,
      ),
    );
  }

  Widget _pendingImage(FyColors colors) {
    final path = _pendingImagePath!;
    final name = path.split(RegExp(r'[\\/]')).last;
    return Container(
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: colors.panel2,
        border: Border.all(color: colors.rule),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Image.file(
              File(path),
              width: 42,
              height: 34,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Icon(
                Icons.broken_image_outlined,
                size: 22,
                color: colors.dim,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: FyMono('将发送图片：$name', size: 10)),
          FyButton(
            '移除',
            kind: FyButtonKind.ghost,
            onPressed: () => setState(() => _pendingImagePath = null),
          ),
        ],
      ),
    );
  }

  Future<void> _fetchCatalog(UpdateCenter updates) async {
    await updates.loadDlcCatalog(refresh: true);
  }

  Future<void> _editPersonality(
    BuildContext context,
    ConfigProvider config,
  ) async {
    final controller = TextEditingController(text: config.chatPersonality);
    final colors = FyColors.of(context);
    await showFyDialog<bool>(
      context,
      builder: (dialogContext) => FyDialog(
        en: 'custom personality',
        title: '自定义聊天性格',
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '用一段前置提示词告诉飞扬娘该怎么说话。它会追加在内置 System Prompt 后面，'
              '每次发送对话时交给本地模型；不会上传到更新服务器。',
              style: FyType.text(12, color: colors.ink2, height: 1.45),
            ),
            const SizedBox(height: 10),
            FyField(
              controller: controller,
              label: '自定义性格（前置提示词）',
              hint: '例如：你是一位耐心的编程老师，说话简短直接，偶尔用可爱的语气词鼓励我。',
              helper: '最多 2000 字；留空或点「恢复默认」会回到默认的飞扬娘性格。',
              maxLines: 5,
              maxLength: 2000,
            ),
          ],
        ),
        actions: [
          FyButton(
            '恢复默认',
            kind: FyButtonKind.ghost,
            onPressed: () async {
              await config.setChatPersonality('');
              if (dialogContext.mounted) {
                Navigator.of(dialogContext, rootNavigator: true).pop(true);
              }
            },
          ),
          FyButton(
            '保存性格',
            icon: Icons.check,
            onPressed: () async {
              await config.setChatPersonality(controller.text);
              if (dialogContext.mounted) {
                Navigator.of(dialogContext, rootNavigator: true).pop(true);
              }
            },
          ),
        ],
      ),
    );
    controller.dispose();
  }

  Future<void> _downloadAndLoad(
    UpdateCenter updates,
    ChatCenter chat,
    DlcPack pack,
  ) async {
    setState(() => _notice = null);
    if (chat.isSelected(pack.id)) {
      // 更新/重装正在使用的模型前先停止旧进程，否则 Windows 会占用 DLC 目录。
      await chat.stopModel();
    }
    await updates.installDlcPack(pack.id);
    if (!mounted) return;
    if (!updates.isPackCurrent(pack)) {
      final message = updates.dlcTask(pack.id).message;
      if (message != null) setState(() => _notice = message);
      return;
    }
    await _loadModel(chat, pack);
  }

  Future<void> _loadModel(ChatCenter chat, DlcPack pack) async {
    setState(() {
      _notice = null;
      _pendingImagePath = null;
    });
    try {
      await chat.loadModel(pack);
    } on ChatException catch (error) {
      if (mounted) setState(() => _notice = error.message);
    }
  }

  Future<void> _toggleAcceleration(
    ConfigProvider config,
    ChatCenter chat,
  ) async {
    final next = config.chatPreferVulkan
        ? ConfigProvider.kChatAccelerationCpu
        : ConfigProvider.kChatAccelerationAuto;
    await config.setChatAcceleration(next);
    if (chat.enginePhase == ChatEnginePhase.ready ||
        chat.enginePhase == ChatEnginePhase.error) {
      await chat.stopModel();
    }
    if (!mounted) return;
    setState(() {
      _notice = next == ConfigProvider.kChatAccelerationAuto
          ? '已启用 Vulkan 优先：按当前架构优先尝试 GPU（Snapdragon Adreno / ARM Mali / AMD Radeon / Intel Arc 等），无可用设备或加载失败时自动回退 CPU。请重新加载模型。'
          : '已切换为仅 CPU：使用当前架构的 CPU 运行时。请重新加载模型。';
    });
  }

  Future<void> _send(ChatCenter chat) async {
    if (chat.generating || chat.enginePhase != ChatEnginePhase.ready) return;
    final text = _input.text;
    final image = _pendingImagePath;
    if (text.trim().isEmpty && image == null) return;
    _clearEnterTracking();
    _suppressInputTracking = true;
    _input.clear();
    _suppressInputTracking = false;
    _lastInputText = '';
    setState(() {
      _notice = null;
      _pendingImagePath = null;
    });
    try {
      await chat.sendMessage(text: text, imagePath: image);
    } on ChatException catch (error) {
      if (!mounted) return;
      // 还没开始生成就失败（如模型被卸载）：恢复刚才的输入与待发图片，方便重试。
      setState(() {
        _notice = error.message;
        if (_input.text.isEmpty) {
          _suppressInputTracking = true;
          _input.value = TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          );
          _suppressInputTracking = false;
          _lastInputText = text;
        }
        _pendingImagePath ??= image;
      });
    }
  }

  Future<void> _pickImage() async {
    if (_picking) return;
    setState(() {
      _picking = true;
      _notice = null;
    });
    try {
      const script =
          r"Add-Type -AssemblyName System.Windows.Forms; "
          r"$d = New-Object System.Windows.Forms.OpenFileDialog; "
          r"$d.Title = 'Select an image'; "
          r"$d.Filter = 'Images (*.png;*.jpg;*.jpeg;*.webp;*.bmp;*.heic;*.heif)|*.png;*.jpg;*.jpeg;*.webp;*.bmp;*.heic;*.heif'; "
          r"$d.Multiselect = $false; "
          r"if ($d.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { [Console]::Out.Write($d.FileName) }";
      final result = await Process.run(
        'powershell.exe',
        ['-NoProfile', '-STA', '-Command', script],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(const Duration(minutes: 5));
      if (result.exitCode != 0) {
        throw ChatException('图片选择窗口打开失败：${result.stderr.toString().trim()}');
      }
      final path = result.stdout.toString().trim();
      if (path.isNotEmpty) {
        // 选择后立即把 HEIC/HEIF 转成 JPEG，预览与发送都给多模态模型可用格式。
        final prepared = await prepareImageForVision(path);
        if (mounted) setState(() => _pendingImagePath = prepared);
      }
    } on TimeoutException {
      if (mounted) setState(() => _notice = '选择图片超时，请重试。');
    } catch (error) {
      if (mounted) setState(() => _notice = '无法选择图片：$error');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _confirmRemovePack(
    UpdateCenter updates,
    ChatCenter chat,
    DlcPack pack,
  ) async {
    final colors = FyColors.of(context);
    final confirmed = await showFyDialog<bool>(
      context,
      builder: (dialogContext) => FyDialog(
        en: 'remove model dlc',
        title: '卸载「${pack.name}」？',
        body: Text(
          '将删除这个聊天模型资源包（${formatBytes(pack.size)}）。'
          '之后需要重新从更新服务器下载才能使用；应用本体和其它资源包不受影响。',
          style: FyType.text(13, color: colors.ink2, height: 1.5),
        ),
        actions: [
          FyButton(
            '取消',
            kind: FyButtonKind.ghost,
            onPressed: () =>
                Navigator.of(dialogContext, rootNavigator: true).pop(false),
          ),
          FyButton(
            '卸载',
            kind: FyButtonKind.danger,
            onPressed: () =>
                Navigator.of(dialogContext, rootNavigator: true).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (chat.isSelected(pack.id)) {
      await chat.stopModel();
    }
    await updates.uninstallDlcPack(pack.id);
    if (!mounted) return;
    final task = updates.dlcTask(pack.id);
    if (task.phase == DlcTaskPhase.error) {
      setState(() => _notice = task.message ?? '卸载失败，请确认模型进程已停止。');
    }
  }
}
