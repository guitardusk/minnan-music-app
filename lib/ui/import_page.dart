import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'package:path/path.dart' as p;

import '../core/taxonomy.dart';
import '../data/track_repository.dart';
import '../models/models.dart';
import '../services/player_service.dart';

/// P7 导入页：选音频 → 逐条填元数据 → 复制进 App 私有目录 → 入库。
///
/// 关键取舍：音频"复制"而不是"引用原路径"。
/// 用户从微信/QQ/相册选来的文件多在临时目录，系统一清理路径就失效，
/// 曲目会变成"文件丢失"。多占一份空间，换来档案不会自己坏掉。
class ImportPage extends StatefulWidget {
  const ImportPage({super.key, required this.repo});

  final TrackRepository repo;

  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  final List<_PendingItem> _pending = [];
  bool _busy = false;
  String _progress = '';

  Future<void> _pick() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.audio,
      allowMultiple: true,
      withData: false,
    );
    if (res == null) return;
    setState(() {
      for (final f in res.files) {
        if (f.path == null) continue;
        _pending.add(_PendingItem(
          path: f.path!,
          title: p.basenameWithoutExtension(f.path!),
        ));
      }
    });
  }

  Future<void> _saveAll() async {
    if (_pending.isEmpty) return;
    setState(() {
      _busy = true;
      _progress = '正在保存…';
    });
    var ok = 0;
    for (final item in _pending) {
      try {
        setState(() => _progress = '保存「${item.title}」(${ok + 1}/${_pending.length})');
        final stored = await widget.repo.copyIntoAppStorage(item.path);
        await widget.repo.insert(Track(
          title: item.title.trim().isEmpty
              ? p.basenameWithoutExtension(item.path)
              : item.title.trim(),
          genre: item.genre,
          subtype: item.subtype,
          men: item.men,
          instruments: item.instruments,
          performer: item.performer.trim().isEmpty ? null : item.performer.trim(),
          region: item.region.trim().isEmpty ? null : item.region.trim(),
          source: item.source.trim().isEmpty ? null : item.source.trim(),
          license: item.license,
          filePath: stored,
          note: item.note.trim().isEmpty ? null : item.note.trim(),
          createdAt: DateTime.now(),
        ));
        ok++;
      } catch (e) {
        debugPrint('导入失败 ${item.path}: $e');
      }
    }
    if (!mounted) return;
    setState(() {
      _pending.clear();
      _busy = false;
      _progress = '';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已导入 $ok 条，到「乐库」看看，或进详情页跑一次听辨')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('导入'),
        actions: [
          if (_pending.isNotEmpty)
            TextButton(
              onPressed: _busy ? null : _saveAll,
              child: const Text('全部保存'),
            ),
        ],
      ),
      body: Column(
        children: [
          if (_busy) LinearProgressIndicator(minHeight: 2),
          if (_busy)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(_progress,
                  style: const TextStyle(fontSize: 12), maxLines: 1),
            ),
          Expanded(
            child: _pending.isEmpty ? _empty() : _list(),
          ),
          if (_pending.isEmpty) _bottomBar(),
        ],
      ),
    );
  }

  Widget _empty() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 40),
          Icon(Icons.file_download_outlined,
              size: 56, color: AppTheme.ink.withValues(alpha: 0.15)),
          const SizedBox(height: 12),
          Center(
            child: Text('还没有待导入的文件',
                style: TextStyle(color: AppTheme.ink.withValues(alpha: 0.5))),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text('支持 wav / mp3 / m4a / flac，可一次选多个',
                style:
                    TextStyle(fontSize: 12, color: AppTheme.ink.withValues(alpha: 0.35))),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF8E7),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '版权提醒：请只导入你自己录制的、或已获得授权的音频。'
              '公开平台的音乐多数仍在版权保护期内，直接导入并分享属于侵权。'
              'App 内置的示例条目只是元数据占位，不含音频。',
              style: TextStyle(
                  fontSize: 12, height: 1.6, color: AppTheme.ink.withValues(alpha: 0.65)),
            ),
          ),
        ],
      );

  Widget _bottomBar() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _pick,
            icon: const Icon(Icons.add),
            label: const Text('选择音频文件'),
          ),
        ),
      );

  Widget _list() => ListView.builder(
        padding: const EdgeInsets.only(bottom: 112),
        itemCount: _pending.length,
        itemBuilder: (_, i) => _itemCard(i),
      );

  Widget _itemCard(int i) {
    final it = _pending[i];
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: ExpansionTile(
        initiallyExpanded: true,
        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
        title: Text(it.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          p.basename(it.path),
          style: TextStyle(fontSize: 11, color: AppTheme.ink.withValues(alpha: 0.4)),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: '试听',
              icon: const Icon(Icons.play_arrow, size: 20),
              onPressed: () => PlayerService.instance.toggle(it.path,
                  title: it.title, genre: it.genre),
            ),
            IconButton(
              tooltip: '移除',
              icon: const Icon(Icons.close, size: 18),
              onPressed: () => setState(() => _pending.removeAt(i)),
            ),
          ],
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Column(
              children: [
                TextFormField(
                  initialValue: it.title,
                  decoration: const InputDecoration(
                      labelText: '曲名', isDense: true),
                  onChanged: (v) => it.title = v,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _genreField(it)),
                    const SizedBox(width: 10),
                    Expanded(child: _menField(it)),
                  ],
                ),
                const SizedBox(height: 10),
                _instrumentsField(it),
                const SizedBox(height: 10),
                TextFormField(
                  decoration: const InputDecoration(
                      labelText: '演唱 / 演奏者', isDense: true),
                  onChanged: (v) => it.performer = v,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        decoration: const InputDecoration(
                            labelText: '地区（泉州/厦门/漳州/台湾…）', isDense: true),
                        onChanged: (v) => it.region = v,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: _licenseField(it)),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  decoration: const InputDecoration(
                      labelText: '来源说明（录音时间、场合、出处）', isDense: true),
                  onChanged: (v) => it.source = v,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  maxLines: 2,
                  decoration: const InputDecoration(
                      labelText: '备注（歌词、曲牌、听感）', isDense: true),
                  onChanged: (v) => it.note = v,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _genreField(_PendingItem it) {
    return DropdownButtonFormField<String>(
      value: it.genre,
      isDense: true,
      decoration: const InputDecoration(labelText: '乐种', isDense: true),
      items: [
        for (final g in Genres.all)
          DropdownMenuItem(value: g, child: Text(g, style: const TextStyle(fontSize: 13))),
      ],
      onChanged: (v) => setState(() => it.genre = v ?? Genres.nanyin),
    );
  }

  Widget _menField(_PendingItem it) {
    return DropdownButtonFormField<String>(
      value: it.men,
      isDense: true,
      decoration: const InputDecoration(labelText: '管门', isDense: true),
      items: [
        for (final m in Men.all)
          DropdownMenuItem(value: m, child: Text(m, style: const TextStyle(fontSize: 13))),
      ],
      onChanged: (v) => setState(() => it.men = v),
    );
  }

  Widget _licenseField(_PendingItem it) {
    const options = ['自有录音', 'CC-BY', 'CC-BY-SA', 'Public Domain', '已获授权', '未知'];
    return DropdownButtonFormField<String>(
      value: options.contains(it.license) ? it.license : '未知',
      isDense: true,
      decoration: const InputDecoration(labelText: '授权', isDense: true),
      items: [
        for (final o in options)
          DropdownMenuItem(value: o, child: Text(o, style: const TextStyle(fontSize: 12))),
      ],
      onChanged: (v) => setState(() => it.license = v ?? '未知'),
    );
  }

  Widget _instrumentsField(_PendingItem it) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          const Padding(
            padding: EdgeInsets.only(right: 4, top: 6),
            child: Text('编制', style: TextStyle(fontSize: 12)),
          ),
          for (final ins in [
            ...Instruments.detectable,
            Instruments.xiaoguan,
            Instruments.shuangling,
            Instruments.sibao,
            Instruments.jiaoluo,
          ])
            FilterChip(
              label: Text(ins, style: const TextStyle(fontSize: 11)),
              selected: it.instruments.contains(ins),
              onSelected: (on) => setState(() {
                if (on) {
                  it.instruments.add(ins);
                } else {
                  it.instruments.remove(ins);
                }
              }),
            ),
        ],
      ),
    );
  }
}

class _PendingItem {
  _PendingItem({
    required this.path,
    required this.title,
  });

  final String path;
  String title;
  String genre = Genres.nanyin;
  String? men;
  String? subtype;
  String license = '未知';
  String performer = '';
  String region = '';
  String source = '';
  String note = '';
  final List<String> instruments = [];

  /// 用来在 UI 上少写判空
  bool get exists => File(path).existsSync();
}
