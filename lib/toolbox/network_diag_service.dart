import 'dart:async';
import 'dart:io';

import 'toolbox_models.dart';
import 'toolbox_service.dart';

class NetworkDiagService {
  const NetworkDiagService();

  Stream<NetworkProbeResult> run({
    Duration timeout = const Duration(seconds: 2),
    List<NetworkProbeTarget>? targets,
  }) => Stream.fromFutures(
    (targets ?? ToolboxService.networkTargets).map(
      (target) => probe(target, timeout: timeout),
    ),
  );

  Future<NetworkProbeResult> probe(
    NetworkProbeTarget target, {
    Duration timeout = const Duration(seconds: 2),
  }) async {
    final timer = Stopwatch()..start();
    try {
      final socket = await Socket.connect(
        target.host,
        target.port,
        timeout: timeout,
      );
      socket.destroy();
      timer.stop();
      return NetworkProbeResult(
        target: target,
        success: true,
        elapsedMilliseconds: timer.elapsedMilliseconds,
      );
    } on SocketException catch (error) {
      timer.stop();
      return NetworkProbeResult(
        target: target,
        success: false,
        elapsedMilliseconds: timer.elapsedMilliseconds,
        error: error.message,
      );
    } on TimeoutException {
      timer.stop();
      return NetworkProbeResult(
        target: target,
        success: false,
        elapsedMilliseconds: timer.elapsedMilliseconds,
        error: '连接超时',
      );
    }
  }

  NetworkHealthSummary evaluate(List<NetworkProbeResult> results) {
    if (results.isEmpty) {
      return const NetworkHealthSummary(
        health: NetworkHealth.unknown,
        title: '尚未检测',
        description: '点击检测后查看几个常用网络服务的 TCP 连通情况。',
      );
    }

    final domesticResults = results
        .where((result) => result.target.kind != ProbeKind.international)
        .toList();
    if (domesticResults.isEmpty) {
      return const NetworkHealthSummary(
        health: NetworkHealth.unknown,
        title: '尚无国内节点结果',
        description: '国际节点仅供参考，不参与本机国内网络状态判断。',
      );
    }

    final anyCampus = domesticResults.any(
      (result) => result.target.kind == ProbeKind.campus && result.success,
    );
    final anyInternet = domesticResults.any(
      (result) => result.target.kind == ProbeKind.internet && result.success,
    );
    final anyDns = domesticResults.any(
      (result) => result.target.kind == ProbeKind.dns && result.success,
    );
    final anyMirror = domesticResults.any(
      (result) => result.target.kind == ProbeKind.mirror && result.success,
    );

    if (!anyCampus && !anyInternet && !anyDns && !anyMirror) {
      return const NetworkHealthSummary(
        health: NetworkHealth.offline,
        title: '未连通检测节点',
        description: '国内与校内检测节点均未连通；请检查网络，或稍后重试。',
      );
    }
    if (!anyInternet && anyCampus) {
      return const NetworkHealthSummary(
        health: NetworkHealth.campusAuthPossible,
        title: '校内节点可达，公网节点未连通',
        description: '可能需要校园网认证，也可能是公网节点暂时不可用。',
      );
    }
    if (!anyInternet && anyDns) {
      return const NetworkHealthSummary(
        health: NetworkHealth.serviceUnavailable,
        title: 'DNS 节点可达，常用网站未连通',
        description: 'DNS 端口可连接，但这不能确认网页服务或互联网访问正常。',
      );
    }
    if (!anyInternet && anyMirror) {
      return const NetworkHealthSummary(
        health: NetworkHealth.serviceUnavailable,
        title: '镜像站可达，常用网站未连通',
        description: '单个镜像站可连接，不代表其他互联网服务均可用。',
      );
    }
    if (!anyCampus && anyInternet) {
      return const NetworkHealthSummary(
        health: NetworkHealth.serviceUnavailable,
        title: '公网可达，川大服务节点未连通',
        description: '可能是教务或统一认证服务暂时不可用；这不代表账号状态。',
      );
    }
    return const NetworkHealthSummary(
      health: NetworkHealth.online,
      title: '检测节点可达',
      description: '检测到校内或公网服务可连接；这只是连通性检查，不检查登录状态。',
    );
  }
}
