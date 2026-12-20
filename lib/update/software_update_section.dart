import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../fy/fy.dart';
import 'update_center.dart';
import 'update_models.dart';

/// 关于页里的「软件更新」区：服务器地址、检查、下载与重启并更新。
class SoftwareUpdateSection extends StatefulWidget {
  const SoftwareUpdateSection({super.key});

  @override
  State<SoftwareUpdateSection> createState() => _SoftwareUpdateSectionState();
}

class _SoftwareUpdateSectionState extends State<SoftwareUpdateSection> {
  late final TextEditingController _serverController;
  String? _localError;

  @override
  void initState() {
    super.initState();
    _serverController = TextEditingController(
      text: context.read<UpdateCenter>().serverUrl,
    );
  }

  @override
  void dispose() {
    _serverController.dispose();
    super.dispose();
  }

  Future<void> _saveAndCheck() async {
    final center = context.read<UpdateCenter>();
    setState(() => _localError = null);
    try {
      await center.setServerUrl(_serverController.text);
      await center.checkForUpdate();
    } catch (error) {
      if (mounted) {
        setState(() => _localError = updateErrorMessage(error));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = FyColors.of(context);
    final center = context.watch<UpdateCenter>();
    final phase = center.updatePhase;
    final manifest = center.availableUpdate;
    final busy =
        phase == UpdatePhase.checking ||
        phase == UpdatePhase.downloading ||
        phase == UpdatePhase.applying;
    final percent = (center.updateProgress * 100).round().clamp(0, 100);

    return FySection(
      en: 'software update',
      cn: '软件更新',
      children: [
        FyMono(
          '当前版本 v${center.currentVersion}（build ${center.currentBuild}）。'
          '填写本机 Win10 更新服务器的局域网地址后，可检查并一键热更新；'
          '更新包不包含图吧工具资源包。',
          size: 11,
        ),
        const SizedBox(height: 10),
        FyField(
          controller: _serverController,
          label: '更新服务器地址',
          hint: 'http://192.168.1.20:8787',
          helper: '例如 http://192.168.1.20:8787；只访问你填写的本机或局域网服务器。',
          error: _localError,
          enabled: !busy,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.done,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FyButton(
              phase == UpdatePhase.checking ? '正在检查' : '保存并检查更新',
              icon: Icons.system_update_alt,
              busy: phase == UpdatePhase.checking,
              onPressed: busy ? null : _saveAndCheck,
            ),
            if (center.stagedUpdate != null &&
                phase != UpdatePhase.downloading &&
                phase != UpdatePhase.applying)
              FyButton(
                phase == UpdatePhase.error ? '重试重启并更新' : '重启并更新',
                icon: Icons.restart_alt,
                onPressed: center.applyUpdateAndRestart,
              ),
            if (center.stagedUpdate == null &&
                manifest != null &&
                (phase == UpdatePhase.available || phase == UpdatePhase.error))
              FyButton(
                '下载更新',
                kind: FyButtonKind.ghost,
                icon: Icons.download,
                onPressed: center.downloadUpdate,
              ),
          ],
        ),
        if (phase == UpdatePhase.downloading) ...[
          const SizedBox(height: 10),
          FyProgress(value: center.updateProgress),
          const SizedBox(height: 5),
          FyMono('正在下载并校验：$percent%', size: 10),
        ],
        if (center.updateMessage != null) ...[
          const SizedBox(height: 9),
          Text(
            center.updateMessage!,
            style: FyType.text(
              12,
              color: phase == UpdatePhase.error ? colors.danger : colors.ink2,
              height: 1.45,
            ),
          ),
        ],
        if (manifest != null && phase != UpdatePhase.upToDate) ...[
          const SizedBox(height: 10),
          FyPanel(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'v${manifest.version} · build ${manifest.build} · '
                  '${formatBytes(manifest.package.size)}',
                  style: FyType.mono(12, weight: 600, color: colors.ink),
                ),
                if (manifest.publishedAt.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  FyMono('发布于 ${manifest.publishedAt}', size: 10),
                ],
                if (manifest.notes.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  for (final note in manifest.notes)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '· $note',
                        style: FyType.text(
                          12,
                          color: colors.ink2,
                          height: 1.45,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
        const FyMono(
          '流程：验签更新清单（Ed25519）→ 下载 → SHA-256 校验 → 解压校验 → '
          '重启时由本地助手替换应用文件。个人数据、PDF worker 和已安装的图吧资源包会保留；'
          '替换前自动备份，失败则回滚并重新启动。',
          size: 10,
        ),
      ],
    );
  }
}
