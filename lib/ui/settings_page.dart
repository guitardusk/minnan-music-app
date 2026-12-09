import 'dart:io';

import 'package:flutter/material.dart';

import '../core/theme.dart';

import '../data/track_repository.dart';
import '../services/export_service.dart';
import '../services/recorder_service.dart';

/// P8 我的 / 设置：统计、导出备份、引擎说明、版权声明。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.repo});

  final TrackRepository repo;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  int _count = 0;
  Map<String, int> _counts = const {};
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await widget.repo.count();
    final g = await widget.repo.genreCounts();
    if (!mounted) return;
    setState(() {
      _count = c;
      _counts = g;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 112),
        children: [
          _stats(),
          _section('数据'),
          _tile(
            icon: Icons.table_chart_outlined,
            title: '导出曲库 CSV',
            subtitle: 'Excel / Numbers 可直接打开，已加 BOM 不乱码',
            onTap: _working ? null : () => _export(csv: true),
          ),
          _tile(
            icon: Icons.data_object,
            title: '导出曲库 JSON',
            subtitle: '完整字段，方便迁移与后续做数据集',
            onTap: _working ? null : () => _export(csv: false),
          ),
          _section('引擎'),
          _tile(
            icon: Icons.graphic_eq,
            title: '听辨引擎状态',
            subtitle: '离线运行 · 音频不上传 · 引擎在原生层计算',
            onTap: () => _showEngineInfo(),
          ),
          _tile(
            icon: Icons.mic_none,
            title: '检测麦克风权限',
            subtitle: '现场录音听辨需要',
            onTap: () async {
              final ok = await RecorderService.instance.hasPermission();
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(ok ? '麦克风权限正常' : '未授权，请到系统设置里打开')),
              );
            },
          ),
          _section('关于'),
          _tile(
            icon: Icons.info_outline,
            title: '版本',
            subtitle: 'V1.0.0 · MVP（离线曲库 + 乐理/乐器听辨）',
            onTap: null,
          ),
          _tile(
            icon: Icons.copyright,
            title: '版权声明',
            subtitle: '素材版权与使用边界',
            onTap: () => _showCopyright(),
          ),
          _tile(
            icon: Icons.map_outlined,
            title: '后续计划',
            subtitle: 'V2：本地大模型问答 · 哼唱找曲 · 谱音对照',
            onTap: () => _showRoadmap(),
          ),
        ],
      ),
    );
  }

  Widget _stats() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.ink.withValues(alpha: 0.08)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text('$_count',
                    style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.primary)),
                const SizedBox(width: 8),
                Text('条曲目',
                    style: TextStyle(
                        fontSize: 12, color: AppTheme.ink.withValues(alpha: 0.45))),
              ],
            ),
            if (_counts.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final e in _counts.entries)
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppTheme.ink.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text('${e.key} ${e.value}',
                          style: const TextStyle(fontSize: 11)),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _section(String s) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
        child: Text(s,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.ink.withValues(alpha: 0.4))),
      );

  Widget _tile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback? onTap,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.ink.withValues(alpha: 0.07)),
      ),
      child: ListTile(
        leading: Icon(icon, size: 20, color: AppTheme.ink.withValues(alpha: 0.6)),
        title: Text(title, style: const TextStyle(fontSize: 14)),
        subtitle: Text(subtitle,
            style: TextStyle(fontSize: 11, color: AppTheme.ink.withValues(alpha: 0.45))),
        trailing: onTap == null
            ? null
            : const Icon(Icons.chevron_right, size: 18),
        onTap: onTap,
      ),
    );
  }

  Future<void> _export({required bool csv}) async {
    setState(() => _working = true);
    try {
      final tracks = await widget.repo.list();
      final f = csv
          ? await ExportService.instance.exportLibraryCsv(tracks)
          : await ExportService.instance.exportLibraryJson(tracks);
      if (!mounted) return;
      await ExportService.instance.share(f);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已生成 ${f.path.split(Platform.pathSeparator).last}'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('导出失败：$e')));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  void _sheet(String title, List<Widget> children) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        builder: (_, ctrl) => ListView(
          controller: ctrl,
          padding: const EdgeInsets.all(18),
          children: [
            Text(title,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  void _showEngineInfo() {
    _sheet('听辨引擎做了什么', [
      _p('1. 解码：把音频解成 22.05kHz 单声道 PCM（原生 MediaCodec / AVAudioFile）。'),
      _p('2. 分帧：每 2048 采样一帧，加汉宁窗，做 FFT 得到频谱。'),
      _p('3. 音高：用 YIN 算法逐帧估基频，得到音高曲线；不稳定的帧标为"无音高"。'),
      _p('4. 调式：把频谱能量折叠到 12 个音级（色谱），与五声/七声模板相关，'
          '得到主音与音阶类型。'),
      _p('5. 管门：按主音音名映射到南音四管门，输出置信度。'
          '（映射关系可由老师校订，见 lib/core/taxonomy.dart）'),
      _p('6. 节拍：从频谱通量包络做自相关，估 BPM。'),
      _p('7. 乐器：按低频能量占比、谐波性、起音密度、频谱质心等特征给各乐器打分。'),
      const SizedBox(height: 8),
      _p('所有计算都在手机本地完成，音频不出设备。'),
    ]);
  }

  void _showCopyright() {
    _sheet('版权声明与使用边界', [
      _p('1. 本 App 只是本地工具，不提供任何在线音乐内容分发。'),
      _p('2. 曲库中的音频全部由使用者自行导入，版权归原权利人。'
          '请只导入你本人录制、或已获授权的音频。'),
      _p('3. App 内置的示例条目只有元数据（曲名、乐种、管门），不含音频文件，'
          '用于演示界面。'),
      _p('4. 导出与分享功能用于学术研究、教学与个人记录。'
          '把他人作品通过分享功能公开传播，可能构成侵权，请自行判断。'),
      _p('5. 南音、歌仔戏等传统曲目本身多已进入公有领域，但'
          '"录音制品"另有邻接权，通常保护期较长，不能因为曲子老就随便用某个录音。'),
    ]);
  }

  void _showRoadmap() {
    _sheet('后续版本计划', [
      _p('V2 · 本地大模型：在手机上跑量化后的中文小模型（llama.cpp），'
          '基于你导入的谱、论文、笔记做本地问答，全程离线。'),
      _p('V2 · 哼唱找曲：唱一句，用音高轮廓匹配曲库里的旋律。'),
      _p('V2 · 谱音对照：工尺谱逐句与音频对齐，跟播高亮。'),
      _p('V2 · 真正的乐器分类模型：用你在 V1 里修正过的标注当训练数据，'
          '替换现在的规则打分。'),
      _p('V3 · 连接器：通过标准接口（MCP）接外部模型与 Agent，'
          '让云端能力为本地曲库服务。'),
    ]);
  }

  Widget _p(String s) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(s,
            style: TextStyle(
                fontSize: 13, height: 1.65, color: AppTheme.ink.withValues(alpha: 0.72))),
      );
}
