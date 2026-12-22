import 'dart:async';
import 'dart:io';

import 'package:feiyang_pet/chat/chat_center.dart';
import 'package:feiyang_pet/chat/chat_service.dart';
import 'package:feiyang_pet/chat/web_search_client.dart';
import 'package:feiyang_pet/providers/config_provider.dart';
import 'package:feiyang_pet/update/update_center.dart';
import 'package:feiyang_pet/update/update_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_test_support.dart';
import 'update_test_support.dart';

class FakeChatWebSearch implements ChatWebSearch {
  final List<String> messages = [];
  WebSearchOutcome outcome = const WebSearchOutcome();

  @override
  Future<WebSearchOutcome> searchForMessage(String message) async {
    messages.add(message);
    return outcome;
  }
}

void main() {
  late Directory root;
  late ConfigProvider config;
  late DlcPack textPack;
  late FakeChatBackend backend;
  late FakeChatWebSearch search;
  late UpdateCenter updates;
  late ChatCenter chat;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    root = makeTestDir('chat_web_search');
    config = ConfigProvider();
    await config.load();
    textPack = makeChatPack(
      id: 'chat-gemma3-1b',
      name: 'Gemma 3 1B',
      modelId: 'gemma3-1b',
      supportsVision: false,
    );
    final service =
        FakeChatUpdateService(
          supportDir: Directory('${root.path}/support'),
          installDir: Directory('${root.path}/install')
            ..createSync(recursive: true),
        )
        ..cachedCatalog = DlcCatalog(
          version: '2026.12',
          packs: [textPack],
        )
        ..installedPacks = [installFakeChatPack(textPack, root: root)];
    updates = UpdateCenter(config: config, service: service);
    await updates.initialize();
    backend = FakeChatBackend();
    search = FakeChatWebSearch();
    chat = ChatCenter(
      updates: updates,
      config: config,
      backend: backend,
      webSearch: search,
    );
    await chat.loadModel(textPack);
  });

  tearDown(() {
    chat.dispose();
    updates.dispose();
    config.dispose();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  test('联网搜索开启：查询词交给搜索层，上下文注入 system 提示词，回答附来源与元信息', () async {
    search.outcome = const WebSearchOutcome(
      searched: true,
      query: '四川大学官网',
      provider: 'bing',
      results: [
        WebSearchResult(
          title: '四川大学',
          url: 'https://www.scu.edu.cn/',
          snippet: '四川大学官方网站',
        ),
      ],
      context: '【联网搜索资料】搜索词：四川大学官网\n[1] 四川大学\nURL: https://www.scu.edu.cn/',
      sources: '\n\n---\n联网搜索：四川大学官网（bing）\n[1] 四川大学 — https://www.scu.edu.cn/',
    );
    backend.replyText = '四川大学官网是 https://www.scu.edu.cn/ [1]。';

    await chat.sendMessage(text: '帮我搜索四川大学官网');

    expect(search.messages, ['帮我搜索四川大学官网']);
    expect(backend.lastSystemPrompt, contains('温柔、自然、简洁'));
    expect(backend.lastSystemPrompt, contains('【联网搜索资料】'));
    expect(backend.lastSystemPrompt, contains('https://www.scu.edu.cn/'));
    expect(chat.messages.last.text, contains('四川大学官网是'));
    expect(chat.messages.last.text, contains('联网搜索：四川大学官网（bing）'));
    expect(chat.messages.last.text, contains('[1] 四川大学 — https://www.scu.edu.cn/'));
    expect(chat.messages.last.meta, contains('已联网搜索 · 1 个来源'));
    expect(chat.searchNotice, contains('已联网搜索「四川大学官网」· bing · 1 个来源'));
    expect(chat.searching, isFalse);
  });

  test('关闭联网搜索：不调用搜索层、不注入上下文、不附来源', () async {
    await config.setChatWebSearch(false);
    expect(config.chatWebSearch, isFalse);
    backend.replyText = '普通本地回答。';
    await chat.sendMessage(text: '帮我搜索四川大学官网');
    expect(search.messages, isEmpty);
    expect(backend.lastSystemPrompt, isNot(contains('【联网搜索资料】')));
    expect(chat.messages.last.text, '普通本地回答。');
    expect(chat.messages.last.meta ?? '', isNot(contains('已联网搜索')));
    expect(chat.searchNotice, isNull);
  });

  test('搜索失败降级：仍用本地模型回答，并展示可操作的搜索提示', () async {
    search.outcome = const WebSearchOutcome(error: '联网搜索超时，请稍后重试。');
    backend.replyText = '本地回答仍然可用。';
    await chat.sendMessage(text: '今天有什么新闻？');
    expect(search.messages, ['今天有什么新闻？']);
    expect(backend.lastSystemPrompt, isNot(contains('【联网搜索资料】')));
    expect(chat.messages.last.text, '本地回答仍然可用。');
    expect(chat.messages.last.meta ?? '', isNot(contains('已联网搜索')));
    expect(chat.searchNotice, '联网搜索超时，请稍后重试。');
    expect(chat.generating, isFalse);
    expect(chat.searching, isFalse);
  });
}
