import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../fy/fy.dart';
import '../plugins/chat_service.dart';

/// 对话 Tab：通用聊天界面，只与 [ChatService] 的协议状态交互。
///
/// 宿主不内置模型、不下载运行时；插件负责推理，这里只渲染流式回复、
/// 错误重试、取消、完整历史与人设（系统提示词）。
class ChatTab extends StatefulWidget {
  const ChatTab({super.key, this.onOpenPlugins});

  /// 没有可用聊天插件时，引导用户去插件管理页。
  final VoidCallback? onOpenPlugins;

  @override
  State<ChatTab> createState() => _ChatTabState();
}

class _ChatTabState extends State<ChatTab> {
  static const _doubleEnterWindow = Duration(milliseconds: 500);

  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  final _scroll = ScrollController();
  late final ChatService _service;
  late final TextEditingController _promptController;

  DateTime? _lastEnterAt;
  int? _lastEnterCursor;
  String _lastInputText = '';
  bool _suppressInputTracking = false;
  bool _inputFocused = false;
  bool _showPromptEditor = false;

  @override
  void initState() {
    super.initState();
    _service = context.read<ChatService>();
    _promptController = TextEditingController(text: _service.systemPrompt);
    _service.addListener(_onServiceChanged);
    _input.addListener(_onInputChanged);
    _inputFocus.addListener(_onInputFocusChanged);
    // 至少一次恢复可能已加载过提示词/本地历史的服务状态。
    // 只有从未启动（noPlugin）时才在该 Tab 首次打开时懒启动；用户主动停止
    // （stopped）或异常（error）时保留状态，由用户点「启动服务 / 重试」决定。
    unawaited(_service.load());
    if (_service.status == ChatServiceStatus.noPlugin) {
      unawaited(_service.start());
    }
  }

  @override
  void dispose() {
    _service.removeListener(_onServiceChanged);
    _input.removeListener(_onInputChanged);
    _inputFocus
      ..removeListener(_onInputFocusChanged)
      ..dispose();
    _input.dispose();
    _scroll.dispose();
    _promptController.dispose();
    super.dispose();
  }

  void _onInputFocusChanged() {
    if (!mounted) return;
    setState(() => _inputFocused = _inputFocus.hasFocus);
  }

  void _onServiceChanged() {
    if (!mounted) return;
    final followBottom =
        !_scroll.hasClients ||
        _scroll.position.pixels >= _scroll.position.maxScrollExtent - 80;
    setState(() {});
    if (!followBottom) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  // ── 输入与发送 ──

  /// 不拦截按键：让回车照常由输入框/输入法插入换行，再从文本变化里识别
  /// 「500ms 内连续两次在相邻位置插入换行」作为发送手势。
  ///
  /// 这样中文输入法用回车确认候选词不会被误判，单次回车（含 Shift+回车）
  /// 只换行；第二次回车插入的换行会被移除，不残留在已发送内容里。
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
    if (isSecondEnter && _service.canSend) {
      final withoutNewlines =
          text.substring(0, cursor - 2) + text.substring(cursor);
      if (withoutNewlines.trim().isNotEmpty) {
        _clearEnterTracking();
        _suppressInputTracking = true;
        _input.value = TextEditingValue(
          text: withoutNewlines,
          selection: TextSelection.collapsed(offset: cursor - 2),
        );
        _suppressInputTracking = false;
        _lastInputText = withoutNewlines;
        scheduleMicrotask(() {
          if (mounted) _send();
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

  void _send() {
    final text = _input.text;
    if (text.trim().isEmpty || !_service.canSend) return;
    final accepted = _service.sendUserMessage(text);
    if (!accepted) return;
    _clearEnterTracking();
    _suppressInputTracking = true;
    _input.clear();
    _suppressInputTracking = false;
    _lastInputText = '';
    if (mounted) setState(() {});
    if (!_inputFocus.hasFocus) _inputFocus.requestFocus();
  }

  // ── 界面 ──

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final service = _service;
    final status = service.status;
    final entries = service.entries;
    final showComposer =
        status == ChatServiceStatus.ready ||
        status == ChatServiceStatus.generating ||
        (status == ChatServiceStatus.error && entries.isNotEmpty);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(context, service),
              const SizedBox(height: 10),
              Expanded(child: _body(context, service)),
              if (_showPromptEditor) ...[
                const SizedBox(height: 8),
                _promptEditor(context, service),
              ],
              if (showComposer) ...[
                const SizedBox(height: 8),
                _composer(context, service),
              ] else if (status == ChatServiceStatus.noPlugin) ...[
                const SizedBox(height: 6),
                Text(
                  '模型与运行时由插件自行管理，宿主不下载、不上传对话内容。',
                  textAlign: TextAlign.center,
                  style: FyType.text(11, color: c.dim),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                '内容由 AI 生成，仅供参考；请勿输入密码等敏感个人信息。',
                textAlign: TextAlign.center,
                style: FyType.text(10, color: c.dim),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context, ChatService service) {
    final c = FyColors.of(context);
    final status = service.status;
    final entries = service.entries;
    final name = service.activePluginName ?? '对话服务';
    final infoLine = _formatInfo(service.info);
    final (String label, FyTone tone) = switch (status) {
      ChatServiceStatus.noPlugin => ('未启用聊天插件', FyTone.neutral),
      ChatServiceStatus.stopped => ('已停止', FyTone.neutral),
      ChatServiceStatus.starting => ('正在启动', FyTone.warn),
      ChatServiceStatus.ready => ('就绪', FyTone.ok),
      ChatServiceStatus.generating =>
        service.isCancelling ? ('停止中', FyTone.warn) : ('生成中', FyTone.accent),
      ChatServiceStatus.error => ('服务异常', FyTone.danger),
    };
    final canRestart =
        status != ChatServiceStatus.noPlugin && !service.isGenerating;
    final canClear = entries.isNotEmpty && !service.isGenerating;
    return FyPanel(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      accentEdge:
          status == ChatServiceStatus.ready ||
          status == ChatServiceStatus.generating,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(Icons.forum_outlined, size: 20, color: c.accentInk),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: FyType.text(14, weight: 600, color: c.ink),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FyTag(label, tone: tone),
                    if (service.model != null) ...[
                      const SizedBox(width: 6),
                      Flexible(child: FyTag(service.model!, tone: FyTone.info)),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  infoLine ?? '模型与运行时由插件管理，宿主不下载。连按两次回车发送。',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: FyType.text(11, color: c.dim, height: 1.35),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FyButton(
                '人设',
                kind: _showPromptEditor
                    ? FyButtonKind.primary
                    : FyButtonKind.ghost,
                icon: Icons.tune,
                onPressed: () {
                  setState(() {
                    _showPromptEditor = !_showPromptEditor;
                    if (_showPromptEditor) {
                      _promptController.text = service.systemPrompt;
                    }
                  });
                },
              ),
              FyButton(
                '清空',
                kind: FyButtonKind.ghost,
                icon: Icons.delete_sweep_outlined,
                onPressed: canClear ? service.clearConversation : null,
              ),
              if (status != ChatServiceStatus.noPlugin)
                FyButton(
                  '重启',
                  kind: FyButtonKind.ghost,
                  icon: Icons.restart_alt,
                  onPressed: canRestart
                      ? () => unawaited(service.restart())
                      : null,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, ChatService service) {
    final status = service.status;
    final entries = service.entries;
    if (status == ChatServiceStatus.noPlugin) {
      return _centeredCard(
        context,
        icon: Icons.extension_outlined,
        title: '还没有可用的聊天插件',
        message:
            '请先安装并启用带 chat 能力的聊天插件（在「工具箱 → 插件管理」里打开开关）。\n'
            '模型与运行时由插件自行管理，宿主不下载模型，也不会上传对话内容。',
        actions: [
          if (widget.onOpenPlugins != null)
            FyButton(
              '打开插件管理',
              icon: Icons.extension_outlined,
              onPressed: widget.onOpenPlugins,
            ),
          FyButton(
            '重新扫描插件',
            kind: FyButtonKind.ghost,
            icon: Icons.refresh,
            onPressed: () => unawaited(service.rescanPlugins()),
          ),
        ],
      );
    }
    if (status == ChatServiceStatus.stopped && entries.isEmpty) {
      return _centeredCard(
        context,
        icon: Icons.pause_circle_outline,
        title: '对话服务已停止',
        message: '模型加载太久或暂时不用时可以停止服务；需要时再启动即可。',
        actions: [
          FyButton(
            '启动服务',
            icon: Icons.play_arrow,
            onPressed: () => unawaited(service.start()),
          ),
        ],
      );
    }
    if (status == ChatServiceStatus.starting && entries.isEmpty) {
      return _centeredCard(
        context,
        icon: Icons.hourglass_top_outlined,
        title: '正在启动对话服务…',
        message:
            '插件正在加载模型或探测运行时，首次加载可能需要一会儿。\n'
            '如果等待太久，可以停止服务后重试，或在插件管理里停用插件。',
        actions: [
          FyButton(
            '停止服务',
            kind: FyButtonKind.ghost,
            icon: Icons.stop_circle_outlined,
            onPressed: () => unawaited(service.shutdown()),
          ),
        ],
      );
    }
    if (status == ChatServiceStatus.error && entries.isEmpty) {
      return _errorPanel(context, service);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (status == ChatServiceStatus.error) ...[
          _errorBanner(context, service),
          const SizedBox(height: 8),
        ],
        if (status == ChatServiceStatus.starting) ...[
          const FyNotice('正在重新启动对话服务，就绪后会自动重试上一轮…', tone: FyTone.warn),
          const SizedBox(height: 8),
        ],
        if (status == ChatServiceStatus.stopped) ...[
          FyNotice(
            '对话服务已停止。点击右侧「启动服务」可重新拉起。',
            tone: FyTone.warn,
            actionLabel: '启动服务',
            onTap: () => unawaited(service.start()),
          ),
          const SizedBox(height: 8),
        ],
        Expanded(
          child: entries.isEmpty
              ? _readyEmptyState(context, service)
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.only(bottom: 6),
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final isLast = index == entries.length - 1;
                    return _MessageBubble(
                      entry: entry,
                      assistantName: service.activePluginName ?? '助手',
                      showRetry:
                          isLast && entry.isError && !service.isGenerating,
                      onRetry: () => unawaited(service.retry()),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _centeredCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String message,
    List<Widget> actions = const [],
  }) {
    final c = FyColors.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: FyPanel(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(icon, size: 34, color: c.dim),
              const SizedBox(height: 10),
              Text(
                title,
                textAlign: TextAlign.center,
                style: FyType.text(16, weight: 600, color: c.ink),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: FyType.text(13, color: c.ink2, height: 1.6),
                ),
              ),
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: actions,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _errorPanel(BuildContext context, ChatService service) {
    final c = FyColors.of(context);
    final stderr = service.stderrTail;
    final message = service.errorMessage ?? '对话服务暂时不可用，请重试。';
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: FyPanel(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.error_outline, size: 22, color: c.danger),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      message,
                      style: FyType.text(
                        14,
                        weight: 600,
                        color: c.ink,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '对话服务没有正常工作。修好插件目录里缺失的文件后，可点击重试；'
                '模型与运行时需要按插件说明自行准备。',
                style: FyType.text(12, color: c.ink2, height: 1.5),
              ),
              if (stderr.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: c.panel2,
                    border: Border.all(color: c.rule),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FyMono('诊断信息（stderr 末尾）', size: 10, color: c.dim),
                      const SizedBox(height: 4),
                      Text(
                        stderr,
                        maxLines: 6,
                        overflow: TextOverflow.ellipsis,
                        style: FyType.text(12, color: c.ink2, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FyButton(
                    '重试',
                    icon: Icons.refresh,
                    onPressed: () => unawaited(service.retry()),
                  ),
                  FyButton(
                    '重启服务',
                    kind: FyButtonKind.ghost,
                    icon: Icons.restart_alt,
                    onPressed: () => unawaited(service.restart()),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _errorBanner(BuildContext context, ChatService service) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FyNotice(
          service.errorMessage ?? '对话服务已退出，请点击重试。',
          tone: FyTone.danger,
          actionLabel: '重试',
          onTap: service.isGenerating ? null : () => unawaited(service.retry()),
        ),
        if (service.stderrTail.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            service.stderrTail,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: FyType.mono(10, color: FyColors.of(context).dim),
          ),
        ],
      ],
    );
  }

  Widget _readyEmptyState(BuildContext context, ChatService service) {
    final c = FyColors.of(context);
    final name = service.activePluginName ?? '助手';
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.chat_bubble_outline, size: 30, color: c.dim),
          const SizedBox(height: 8),
          Text(
            '和$name 聊聊吧',
            style: FyType.text(15, weight: 600, color: c.ink2),
          ),
          const SizedBox(height: 4),
          Text(
            '输入问题后连按两次回车发送；每轮都会带上完整历史。',
            textAlign: TextAlign.center,
            style: FyType.text(12, color: c.dim),
          ),
        ],
      ),
    );
  }

  Widget _composer(BuildContext context, ChatService service) {
    final c = FyColors.of(context);
    final canSend = service.canSend && _input.text.trim().isNotEmpty;
    final generating = service.isGenerating;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FyFieldBox(
          focused: _inputFocused,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: TextField(
            controller: _input,
            focusNode: _inputFocus,
            minLines: 2,
            maxLines: 6,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            cursorColor: c.accent,
            style: FyType.text(14, color: c.ink, height: 1.5),
            decoration: InputDecoration.collapsed(
              hintText: generating
                  ? '可以先把下一条草稿写在这里；回复结束后再发送…'
                  : '输入消息…（回车换行，连按两次回车发送）',
              hintStyle: FyType.text(14, color: c.dim, height: 1.5),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                generating
                    ? (service.isCancelling ? '正在停止本轮生成…' : '正在生成回复，可先输入下一条草稿…')
                    : (service.status == ChatServiceStatus.ready
                          ? 'Enter 换行 · 500ms 内连按两次 Enter 发送'
                          : '等待服务恢复后可继续发送'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: FyType.text(11, color: c.dim),
              ),
            ),
            const SizedBox(width: 8),
            if (generating) ...[
              FyButton(
                service.isCancelling ? '停止中…' : '停止',
                kind: FyButtonKind.danger,
                icon: Icons.stop_circle_outlined,
                onPressed: service.isCancelling ? null : service.cancel,
              ),
              const SizedBox(width: 8),
            ],
            FyButton('发送', icon: Icons.send, onPressed: canSend ? _send : null),
          ],
        ),
      ],
    );
  }

  Widget _promptEditor(BuildContext context, ChatService service) {
    final c = FyColors.of(context);
    return FyPanel(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '人设 / 系统提示词',
                  style: FyType.text(13, weight: 600, color: c.ink),
                ),
              ),
              FyMono(
                '${_promptController.text.length}/$maxChatSystemPromptLength',
                size: 10,
                color: c.dim,
              ),
            ],
          ),
          const SizedBox(height: 8),
          FyField(
            controller: _promptController,
            hint: '默认是简洁的中文助手人设；每轮请求会作为 system 消息发给插件。',
            maxLines: 5,
            maxLength: maxChatSystemPromptLength,
            onChanged: (_) {
              if (mounted) setState(() {});
            },
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FyButton(
                '保存人设',
                icon: Icons.save_outlined,
                onPressed: () async {
                  await service.setSystemPrompt(_promptController.text);
                  if (!mounted) return;
                  setState(() {
                    _promptController.text = service.systemPrompt;
                  });
                },
              ),
              FyButton(
                '恢复默认',
                kind: FyButtonKind.ghost,
                icon: Icons.undo,
                onPressed: () async {
                  await service.resetSystemPrompt();
                  if (!mounted) return;
                  setState(() {
                    _promptController.text = service.systemPrompt;
                  });
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  String? _formatInfo(Map<String, Object?>? info) {
    if (info == null || info.isEmpty) return null;
    final parts = <String>[];
    for (final entry in info.entries) {
      final value = entry.value;
      if (value is String || value is num || value is bool) {
        final text = '$value'.trim();
        if (text.isNotEmpty) parts.add('${entry.key}: $text');
      }
    }
    if (parts.isEmpty) return null;
    final joined = parts.join(' · ');
    return joined.length > 120 ? '${joined.substring(0, 120)}…' : joined;
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.entry,
    required this.assistantName,
    required this.showRetry,
    required this.onRetry,
  });

  final ChatEntry entry;
  final String assistantName;
  final bool showRetry;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final isUser = entry.isUser;
    final meta = _metaText(entry);
    final Widget content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (entry.content.isNotEmpty)
          Text(
            entry.content,
            style: FyType.text(
              14,
              color: entry.isError && entry.content.isEmpty ? c.danger : c.ink,
              height: 1.55,
            ),
          ),
        if (entry.isStreaming && entry.content.isEmpty)
          Text('正在思考…', style: FyType.text(13, color: c.dim, height: 1.5)),
        if (entry.content.isNotEmpty && entry.isStreaming)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: FyMono('生成中…', size: 10, color: c.accentInk),
          ),
        if (entry.isError) ...[
          if (entry.content.isNotEmpty) const SizedBox(height: 6),
          Text(
            '回答失败：${entry.errorText ?? '未知错误'}',
            style: FyType.text(13, color: c.danger, height: 1.45),
          ),
          if (showRetry) ...[
            const SizedBox(height: 6),
            FyButton(
              '重试',
              kind: FyButtonKind.ghost,
              icon: Icons.refresh,
              onPressed: onRetry,
            ),
          ],
        ],
        if (entry.status == ChatEntryStatus.cancelled) ...[
          if (entry.content.isNotEmpty) const SizedBox(height: 6),
          Text(
            entry.content.isEmpty ? '已停止生成' : '已停止生成（以上为已输出的部分）',
            style: FyType.text(12, color: c.dim, height: 1.4),
          ),
        ],
        if (meta != null) ...[
          const SizedBox(height: 6),
          FyMono(meta, size: 10, color: c.dim),
        ],
      ],
    );

    final Widget bubble = isUser
        ? Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: c.panel2,
              border: Border.all(color: c.rule),
            ),
            child: content,
          )
        : FyPanel(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            accentEdge: true,
            child: content,
          );

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(
          padding: EdgeInsets.only(
            top: 8,
            left: isUser ? 56 : 0,
            right: isUser ? 0 : 56,
          ),
          child: Column(
            crossAxisAlignment: isUser
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: FyMono(
                  isUser ? '你' : assistantName,
                  size: 9,
                  color: c.dim,
                ),
              ),
              bubble,
            ],
          ),
        ),
      ),
    );
  }

  String? _metaText(ChatEntry entry) {
    if (entry.isStreaming || entry.isUser) return null;
    final parts = <String>[];
    final elapsed = entry.elapsed;
    if (elapsed != null) {
      final ms = elapsed.inMilliseconds;
      parts.add(
        '用时 ${ms < 1000 ? '${ms}ms' : '${(ms / 1000).toStringAsFixed(1)}s'}',
      );
    }
    final usage = entry.usage;
    if (usage != null && !usage.isEmpty) {
      final tokens = <String>[];
      if (usage.promptTokens != null) tokens.add('输入 ${usage.promptTokens}');
      if (usage.completionTokens != null) {
        tokens.add('输出 ${usage.completionTokens}');
      }
      parts.add('${tokens.join(' / ')} tokens');
    }
    return parts.isEmpty ? null : parts.join(' · ');
  }
}
