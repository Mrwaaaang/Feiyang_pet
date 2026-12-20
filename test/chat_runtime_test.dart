import 'package:feiyang_pet/chat/chat_service.dart';
import 'package:feiyang_pet/providers/config_provider.dart';
import 'package:feiyang_pet/update/update_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_test_support.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('按架构和加速偏好排列运行时：Vulkan 优先、CPU 回退、绝不跨架构', () {
    final pack = makeChatPack(
      id: 'chat-gemma3-1b',
      name: 'Gemma 3 1B',
      modelId: 'gemma3-1b',
      supportsVision: false,
    );
    final spec = pack.chat!;
    expect(spec.runtimes.map((r) => r.id), [
      'x64-vulkan',
      'x64-cpu',
      'arm64-vulkan',
      'arm64-cpu',
    ]);
    expect(
      selectChatRuntimes(
        spec,
        arch: 'x64',
        preferVulkan: true,
      ).map((r) => r.id),
      ['x64-vulkan', 'x64-cpu'],
    );
    expect(
      selectChatRuntimes(
        spec,
        arch: 'x64',
        preferVulkan: false,
      ).map((r) => r.id),
      ['x64-cpu'],
    );
    expect(
      selectChatRuntimes(
        spec,
        arch: 'arm64',
        preferVulkan: true,
      ).map((r) => r.id),
      ['arm64-vulkan', 'arm64-cpu'],
    );
    expect(
      selectChatRuntimes(
        spec,
        arch: 'arm64',
        preferVulkan: false,
      ).map((r) => r.id),
      ['arm64-cpu'],
    );
    expect(selectChatRuntimes(spec, arch: 'mips', preferVulkan: true), isEmpty);
    expect(
      selectChatRuntimes(
        spec,
        arch: currentChatArch(),
        preferVulkan: true,
      ).first.arch,
      currentChatArch(),
    );
  });

  test('旧清单没有 runtimes 时兼容为单一 x64 CPU 运行时', () {
    final legacy = DlcPack.fromJson({
      'id': 'chat-legacy',
      'name': 'Legacy',
      'version': '2026.12',
      'category': 'chat',
      'size': 100,
      'sha256': 'a' * 64,
      'url': '/models/legacy.zip',
      'chat': {
        'modelId': 'legacy',
        'runtime': 'llama.cpp',
        'quantization': 'Q4',
        'contextLength': 1024,
        'supportsVision': false,
        'serverExe': 'runtime/llama-server.exe',
        'modelFile': 'models/legacy.gguf',
        'mmprojFile': null,
      },
    });
    final runtimes = legacy.chat!.runtimes;
    expect(runtimes.single.id, 'x64-cpu');
    expect(runtimes.single.arch, 'x64');
    expect(runtimes.single.backend, 'cpu');
    expect(
      selectChatRuntimes(legacy.chat!, arch: 'arm64', preferVulkan: true),
      isEmpty,
    );
  });

  test('解析 Vulkan 设备列表并选择默认/指定设备', () {
    const output = '''
Available devices:
  Vulkan0: NVIDIA GeForce RTX 5080 Laptop GPU (16003 MiB, 15224 MiB free)
  Vulkan1: AMD Radeon(TM) 610M (48828 MiB, 46386 MiB free)
  Vulkan2: Intel(R) Arc(TM) Graphics (16384 MiB, 16000 MiB free)
  Vulkan3: Qualcomm(R) Adreno(TM) X1-85 GPU (8192 MiB, 8000 MiB free)
  Vulkan4: Mali-G720-Immortalis (8192 MiB, 8000 MiB free)
''';
    final devices = parseVulkanDevices(output);
    expect(devices.length, 5);
    expect(devices[1].id, 'Vulkan1');
    expect(devices[1].name, 'AMD Radeon(TM) 610M');
    expect(devices[1].memory, '48828 MiB, 46386 MiB free');
    expect(devices[2].name, 'Intel(R) Arc(TM) Graphics');
    expect(devices[3].name, 'Qualcomm(R) Adreno(TM) X1-85 GPU');
    expect(devices[4].name, 'Mali-G720-Immortalis');
    expect(pickVulkanDevice(devices)?.id, 'Vulkan0');
    expect(
      pickVulkanDevice(devices, forcedDevice: 'Vulkan1')?.name,
      contains('Radeon'),
    );
    expect(
      pickVulkanDevice(devices, forcedDevice: 'Mali-G720-Immortalis')?.id,
      'Vulkan4',
    );
    expect(pickVulkanDevice(devices, forcedDevice: 'Vulkan99')?.id, 'Vulkan0');
    expect(pickVulkanDevice(const []), isNull);
    expect(
      parseVulkanDevices('No devices found\n  Vulkan0: bad line'),
      isEmpty,
    );
  });

  test('Vulkan 加速开关持久化到本机配置，默认开启 Vulkan 优先', () async {
    final config = ConfigProvider();
    await config.load();
    expect(config.chatPreferVulkan, isTrue);
    expect(config.chatAcceleration, ConfigProvider.kChatAccelerationAuto);
    await config.setChatAcceleration(ConfigProvider.kChatAccelerationCpu);
    expect(config.chatPreferVulkan, isFalse);
    final reloaded = ConfigProvider();
    await reloaded.load();
    expect(reloaded.chatAcceleration, ConfigProvider.kChatAccelerationCpu);
    await reloaded.setChatAcceleration(ConfigProvider.kChatAccelerationAuto);
    expect(reloaded.chatPreferVulkan, isTrue);
    config.dispose();
    reloaded.dispose();
  });
}
