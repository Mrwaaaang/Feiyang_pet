import 'package:flutter_test/flutter_test.dart';

import 'package:feiyang_pet/toolbox/network_diag_service.dart';
import 'package:feiyang_pet/toolbox/toolbox_models.dart';
import 'package:feiyang_pet/toolbox/toolbox_service.dart';

void main() {
  group('ToolboxService', () {
    test('user-facing categories contain curated tools', () {
      for (final category in ToolboxCategory.values) {
        expect(ToolboxService.itemsFor(category), isNotEmpty);
      }
      expect(
        ToolboxService.items.map((item) => item.category).toSet(),
        containsAll(ToolboxCategory.values),
      );
    });

    test('search finds tools by name, purpose, and category', () {
      expect(ToolboxService.searchItems('7-zip').single.id, '7zip');
      expect(ToolboxService.searchItems('Java').single.id, 'java-temurin');
      expect(
        ToolboxService.searchItems('显卡驱动').map((item) => item.category),
        everyElement(ToolboxCategory.drivers),
      );
      expect(
        ToolboxService.searchItems('启动盘').map((item) => item.id),
        contains('ventoy'),
      );
      expect(
        ToolboxService.searchItems('常用运行库').map((item) => item.id),
        contains('dotnet'),
      );
    });

    test('third-party downloads are identified and every URL uses HTTPS', () {
      final mirror = ToolboxService.items.singleWhere(
        (item) => item.id == 'next-itellyou',
      );
      expect(mirror.isOfficialSource, isFalse);
      expect(mirror.detail, contains('第三方'));
      for (final item in ToolboxService.items) {
        expect(Uri.parse(item.officialUrl).scheme, 'https');
        if (item.downloadUrl != null) {
          expect(Uri.parse(item.downloadUrl!).scheme, 'https');
        }
      }
    });

    test('troubleshooting commands are searchable and risk-labeled', () {
      final sfc = ToolboxService.searchCommands('sfc').single;
      expect(sfc.requiresAdmin, isTrue);
      expect(sfc.risk, CommandRisk.safe);
      expect(
        ToolboxService.commands
            .singleWhere((command) => command.id == 'winsock')
            .risk,
        CommandRisk.caution,
      );
      expect(
        ToolboxService.commands
            .singleWhere((command) => command.id == 'renew-ip')
            .risk,
        CommandRisk.caution,
      );
      expect(ToolboxService.searchCommands('no-such-command'), isEmpty);
    });

    test('opening a non-HTTPS URL is rejected before launching a process', () {
      expect(
        () => ToolboxService.openUrl('http://example.com'),
        throwsArgumentError,
      );
    });
  });

  group('NetworkDiagService', () {
    const service = NetworkDiagService();

    test('reports offline when all fixed targets fail', () {
      final results = [
        for (final target in ToolboxService.networkTargets)
          NetworkProbeResult(
            target: target,
            success: false,
            elapsedMilliseconds: 10,
          ),
      ];

      expect(service.evaluate(results).health, NetworkHealth.offline);
    });

    test(
      'international nodes do not make a disconnected domestic network online',
      () {
        final internationalTarget = ToolboxService.networkTargets.firstWhere(
          (target) => target.kind == ProbeKind.international,
        );
        final domesticTargets = ToolboxService.networkTargets.where(
          (target) => target.kind != ProbeKind.international,
        );
        final results = [
          for (final target in domesticTargets)
            NetworkProbeResult(
              target: target,
              success: false,
              elapsedMilliseconds: 10,
            ),
          NetworkProbeResult(
            target: internationalTarget,
            success: true,
            elapsedMilliseconds: 20,
          ),
        ];

        expect(service.evaluate(results).health, NetworkHealth.offline);
      },
    );

    test('does not claim campus reachability from public DNS alone', () {
      final dnsTarget = ToolboxService.networkTargets.firstWhere(
        (target) => target.kind == ProbeKind.dns,
      );
      final result = service.evaluate([
        NetworkProbeResult(
          target: dnsTarget,
          success: true,
          elapsedMilliseconds: 10,
        ),
      ]);

      expect(result.health, NetworkHealth.serviceUnavailable);
      expect(result.title, contains('DNS 节点'));
    });

    test(
      'distinguishes reachable internet from unavailable campus endpoints',
      () {
        final internetTarget = ToolboxService.networkTargets.firstWhere(
          (target) => target.kind == ProbeKind.internet,
        );
        final result = service.evaluate([
          NetworkProbeResult(
            target: internetTarget,
            success: true,
            elapsedMilliseconds: 10,
          ),
        ]);

        expect(result.health, NetworkHealth.serviceUnavailable);
      },
    );
  });
}
