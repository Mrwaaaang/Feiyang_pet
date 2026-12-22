import 'dart:async';

import 'package:flutter/foundation.dart';

import '../providers/config_provider.dart';
import '../update/update_center.dart';
import '../update/update_models.dart';
import 'chat_service.dart';
import 'image_converter.dart';
import 'web_search_client.dart';

enum ChatEnginePhase { stopped, starting, ready, error }

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.fromUser,
    required this.text,
    this.imagePath,
    this.meta,
  });

  final int id;
  final bool fromUser;
  final String text;
  final String? imagePath;
  final String? meta;
}

const String kChatSystemPrompt =
    '你是「飞扬娘」，住在用户 Windows 桌面上的 AI 小助手。'
    '用简体中文自然、简洁地回答；不确定时直接说明。'
    '如果用户发来图片，先观察图片中真正可见的内容，再回答或描述，不要编造看不清的细节。';

/// 把用户的自定义性格拼在内置前缀后面；内置部分负责身份、语言与图片诚实性。
String buildChatSystemPrompt(String personality) {
  final custom = personality.trim();
  if (custom.isEmpty) return kChatSystemPrompt;
  return '$kChatSystemPrompt\n\n'
      '【用户自定义性格（前置提示词，请优先遵守语气与说话方式；仍须诚实、不得编造图片细节）】\n'
      '$custom';
}

/// 聊天页的共享状态：模型选择/加载、对话历史、生成状态与本地后端生命周期。
class ChatCenter extends ChangeNotifier {
  ChatCenter({
    required UpdateCenter updates,
    required ConfigProvider config,
    ChatBackend? backend,
    ChatWebSearch? webSearch,
  }) : _updates = updates,
       _config = config,
       _backend = backend ?? LlamaChatBackend(),
       _webSearch = webSearch ?? BridgeWebSearch();

  final UpdateCenter _updates;
  final ConfigProvider _config;
  final ChatBackend _backend;
  final ChatWebSearch _webSearch;

  ChatEnginePhase _phase = ChatEnginePhase.stopped;
  String? _selectedPackId;
  String? _engineMessage;
  String? _generationError;
  bool _generating = false;
  bool _searching = false;
  String? _searchNotice;
  bool _disposed = false;
  int _nextMessageId = 1;
  int _loadToken = 0;
  int _generationToken = 0;
  final List<ChatMessage> _messages = [];

  ChatEnginePhase get enginePhase => _phase;
  String? get selectedPackId => _selectedPackId;
  String? get engineMessage => _engineMessage;
  String? get generationError => _generationError;
  bool get generating => _generating;
  bool get searching => _searching;
  String? get searchNotice => _searchNotice;
  List<ChatMessage> get messages => List.unmodifiable(_messages);
  String get logTail => _backend.logTail;
  String get systemPrompt => buildChatSystemPrompt(_config.chatPersonality);
  String get runtimeLabel => _backend.runtimeLabel;

  DlcPack? get selectedPack {
    final id = _selectedPackId;
    if (id == null) return null;
    for (final pack in _updates.dlcCatalog?.chatPacks ?? const <DlcPack>[]) {
      if (pack.id == id) return pack;
    }
    return _updates.installedPackById(id)?.pack;
  }

  bool isSelected(String packId) => _selectedPackId == packId;

  bool isActive(String packId) =>
      _selectedPackId == packId &&
      (_phase == ChatEnginePhase.ready || _phase == ChatEnginePhase.starting);

  bool get supportsVision => selectedPack?.chat?.supportsVision ?? false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// 加载已安装的聊天模型；切换模型会停止旧进程并清空当前对话。
  Future<void> loadModel(DlcPack pack) async {
    final spec = pack.chat;
    if (!pack.isChatModel || spec == null) {
      throw const ChatException('这个资源包不是聊天模型。');
    }
    if (_generating) {
      throw const ChatException('正在生成回答，请等待完成后再切换模型。');
    }
    if (_phase == ChatEnginePhase.starting) {
      throw const ChatException('模型正在加载，请稍候。');
    }
    if (_selectedPackId == pack.id && _phase == ChatEnginePhase.ready) {
      return;
    }
    final installed = _updates.installedPackById(pack.id);
    if (installed == null) {
      throw ChatException('请先下载安装「${pack.name}」资源包。');
    }
    if (installed.pack.version != pack.version ||
        installed.pack.sha256 != pack.sha256) {
      throw ChatException('「${pack.name}」资源包有更新，请点「更新」重新下载安装。');
    }
    if (_selectedPackId != null && _selectedPackId != pack.id) {
      _messages.clear();
    }
    final token = ++_loadToken;
    _selectedPackId = pack.id;
    _phase = ChatEnginePhase.starting;
    _engineMessage = '正在加载 ${pack.name}…首次加载大模型可能需要几十秒。';
    _generationError = null;
    _notify();
    try {
      await _backend.start(installed, preferVulkan: _config.chatPreferVulkan);
    } on ChatException catch (error) {
      if (token != _loadToken) return;
      _phase = ChatEnginePhase.error;
      _engineMessage = error.message;
      _notify();
      return;
    } catch (error) {
      if (token != _loadToken) return;
      _phase = ChatEnginePhase.error;
      _engineMessage = '模型加载失败：$error';
      _notify();
      return;
    }
    if (token != _loadToken) {
      await _backend.stop();
      return;
    }
    _phase = ChatEnginePhase.ready;
    _engineMessage = '${pack.name} 已就绪 · ${_backend.runtimeLabel}';
    _notify();
  }

  /// 停止当前模型进程释放内存；不卸载资源包。已安装的模型可再次加载。
  Future<void> stopModel() async {
    _loadToken++;
    _generationToken++;
    _generating = false;
    _searching = false;
    _searchNotice = null;
    _phase = ChatEnginePhase.stopped;
    _engineMessage = _selectedPackId == null ? null : '模型已停止，点击「加载」可重新使用。';
    _generationError = null;
    _notify();
    await _backend.stop();
  }

  Future<void> sendMessage({required String text, String? imagePath}) async {
    final trimmed = text.trim();
    final hasImage = imagePath != null && imagePath.trim().isNotEmpty;
    if (trimmed.isEmpty && !hasImage) return;
    if (_generating) {
      throw const ChatException('上一条回答还在生成中，请稍候。');
    }
    final pack = selectedPack;
    final spec = pack?.chat;
    if (pack == null || spec == null) {
      throw const ChatException('请先选择并加载一个聊天模型。');
    }
    if (_phase != ChatEnginePhase.ready) {
      throw ChatException(_engineMessage ?? '模型尚未加载完成。');
    }
    if (hasImage && !spec.supportsVision) {
      throw ChatException('${pack.name} 官方仅支持文本对话，图片请切换到 Gemma 4 E4B。');
    }
    _generationError = null;
    var normalizedImage = hasImage ? imagePath.trim() : null;
    if (normalizedImage != null) {
      // 多模态模型不能直接识别 HEIC/HEIF：输入前先转成缩放后的 JPEG。
      try {
        normalizedImage = await prepareImageForVision(normalizedImage);
      } on FormatException catch (error) {
        throw ChatException(error.message);
      } catch (error) {
        throw ChatException('图片格式转换失败：$error');
      }
    }
    final userMessage = ChatMessage(
      id: _nextMessageId++,
      fromUser: true,
      text: trimmed,
      imagePath: normalizedImage,
    );
    _messages.add(userMessage);
    _generating = true;
    _searching = false;
    _searchNotice = null;
    final token = ++_generationToken;
    _notify();
    var assistantId = -1;
    var assistantText = '';
    try {
      final turns = [
        for (final message in _messages)
          ChatTurn(
            fromUser: message.fromUser,
            text: message.text,
            imagePath: message.fromUser ? normalizedImageFor(message) : null,
          ),
      ];
      // 通用联网搜索：由插件搜索层按统一配置决定是否检索；资料注入 system 提示词，
      // 回答完成后在气泡末尾附来源列表。搜索失败只记录提示，不阻断本地回答。
      var prompt = systemPrompt;
      WebSearchOutcome? search;
      if (_config.chatWebSearch && trimmed.isNotEmpty) {
        _searching = true;
        _searchNotice = '正在联网搜索…';
        _notify();
        try {
          search = await _webSearch.searchForMessage(trimmed);
        } catch (error) {
          search = WebSearchOutcome(error: '联网搜索失败：$error');
        }
        _searching = false;
        if (token != _generationToken) return;
        if (search.searched && search.context.trim().isNotEmpty) {
          prompt = '$prompt\n\n${search.context}';
          _searchNotice =
              '已联网搜索「${search.query}」· ${search.provider} · ${search.results.length} 个来源';
        } else if (search.error != null && search.error!.trim().isNotEmpty) {
          _searchNotice = search.error;
        } else {
          _searchNotice = null;
        }
        _notify();
        final directAnswer = search.directAnswer.trim();
        if (directAnswer.isNotEmpty) {
          // 天气实时数据 / 缺少城市澄清：直接返回确定性答案，不调用本地小模型。
          _messages.add(
            ChatMessage(
              id: _nextMessageId++,
              fromUser: false,
              text: '$directAnswer${search.sources}',
              meta: search.searched
                  ? '联网实时数据 · ${search.provider} · 未经模型改写'
                  : '搜索提示 · 未调用模型',
            ),
          );
          _searchNotice = search.searched
              ? '已联网搜索「${search.query}」· ${search.provider} · 实时数据'
              : '需要城市名 · 请说「成都天气」或在 chat_search.json 填 default_city';
          _notify();
          return;
        }
      }
      final reply = await _backend.send(
        modelId: spec.modelId,
        turns: turns,
        systemPrompt: prompt,
        onDelta: (delta) {
          if (token != _generationToken || delta.isEmpty) return;
          assistantText += delta;
          if (assistantId == -1) {
            assistantId = _nextMessageId++;
            _messages.add(
              ChatMessage(
                id: assistantId,
                fromUser: false,
                text: assistantText,
              ),
            );
          } else {
            final index = _messages.indexWhere(
              (message) => message.id == assistantId,
            );
            if (index != -1) {
              _messages[index] = ChatMessage(
                id: assistantId,
                fromUser: false,
                text: assistantText,
              );
            }
          }
          _notify();
        },
      );
      if (token != _generationToken) return;
      final parts = <String>[
        if (search != null && search.searched)
          '已联网搜索 · ${search.results.length} 个来源',
        if (reply.duration != null)
          '${(reply.duration!.inMilliseconds / 1000).toStringAsFixed(1)} 秒',
        if (reply.completionTokens != null) '${reply.completionTokens} tokens',
      ];
      final meta = parts.isEmpty ? null : parts.join(' · ');
      final warning = search == null || !search.searched
          ? ''
          : _groundingWarning(reply.text, search);
      final finalText = search != null && search.searched
          ? '${reply.text}${warning.isEmpty ? '' : '\n\n$warning'}${search.sources}'
          : reply.text;
      if (assistantId == -1) {
        _messages.add(
          ChatMessage(
            id: _nextMessageId++,
            fromUser: false,
            text: finalText,
            meta: meta,
          ),
        );
      } else {
        final index = _messages.indexWhere(
          (message) => message.id == assistantId,
        );
        if (index != -1) {
          _messages[index] = ChatMessage(
            id: assistantId,
            fromUser: false,
            text: finalText,
            meta: meta,
          );
        }
      }
    } on ChatException catch (error) {
      if (token == _generationToken) {
        _generationError = error.message;
        _markPartialReplyInterrupted(assistantId, assistantText);
      }
    } catch (error) {
      if (token == _generationToken) {
        _generationError = '对话失败：$error';
        _markPartialReplyInterrupted(assistantId, assistantText);
      }
    } finally {
      if (token == _generationToken) {
        _generating = false;
        _searching = false;
        _notify();
      }
    }
  }

  /// 回答落地校验：模型写出检索来源之外的网址时明确提示，请以下方来源为准。
  String _groundingWarning(String answer, WebSearchOutcome search) {
    final hosts = <String>{};
    for (final r in search.results) {
      try {
        hosts.add(Uri.parse(r.url).host.toLowerCase());
      } catch (_) {}
    }
    final bad = <String>[];
    for (final m in RegExp(r'https?://[^\s，。；、）)】"\]]+').allMatches(answer)) {
      final url = m.group(0)!.replaceFirst(RegExp(r'[.,;:!?]+$'), '');
      try {
        final host = Uri.parse(url).host.toLowerCase();
        if (host.isNotEmpty && hosts.contains(host)) continue;
      } catch (_) {}
      if (!bad.contains(url)) bad.add(url);
    }
    if (bad.isEmpty) return '';
    return '⚠️ 来源校验：回答中的链接 ${bad.take(2).join('、')} 未出现在本次检索来源中，可能是模型编造，请以下方来源列表为准。';
  }

  /// 流式生成中途失败/断开时保留已显示的正文，并标记为中断。
  void _markPartialReplyInterrupted(int assistantId, String partialText) {
    if (assistantId == -1 || partialText.trim().isEmpty) return;
    final index = _messages.indexWhere((message) => message.id == assistantId);
    if (index == -1) return;
    _messages[index] = ChatMessage(
      id: assistantId,
      fromUser: false,
      text: partialText.trim(),
      meta: '回答中断',
    );
  }

  String? normalizedImageFor(ChatMessage message) {
    if (message.imagePath == null || message.imagePath!.trim().isEmpty) {
      return null;
    }
    return message.imagePath!.trim();
  }

  void clearConversation() {
    if (_generating) {
      throw const ChatException('请等待当前回答完成后再清空对话。');
    }
    _messages.clear();
    _generationError = null;
    _searchNotice = null;
    _notify();
  }

  /// 应用退出前由 WindowService 的 beforeQuit 钩子调用，确保不留下推理子进程。
  Future<void> shutdown() async {
    _loadToken++;
    _generationToken++;
    _generating = false;
    _searching = false;
    _phase = ChatEnginePhase.stopped;
    await _backend.stop();
  }

  @override
  void dispose() {
    _disposed = true;
    _loadToken++;
    _generationToken++;
    unawaited(_backend.stop());
    super.dispose();
  }
}
