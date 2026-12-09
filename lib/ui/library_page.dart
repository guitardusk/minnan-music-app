import 'package:flutter/material.dart';

import '../core/taxonomy.dart';
import '../data/track_repository.dart';
import '../models/models.dart';
import 'search_page.dart';
import 'track_detail_page.dart';

/// P2 曲库列表：乐种筛选 + 曲目行。
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, required this.repo});

  final TrackRepository repo;

  @override
  State<LibraryPage> createState() => LibraryPageState();
}

class LibraryPageState extends State<LibraryPage> {
  String? _genre;
  List<Track> _tracks = const [];
  Map<String, int> _counts = const {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    reload();
  }

  /// 供外部（比如导入完成后）触发刷新
  Future<void> reload() async {
    setState(() => _loading = true);
    final list = await widget.repo.list(genre: _genre);
    final counts = await widget.repo.genreCounts();
    if (!mounted) return;
    setState(() {
      _tracks = list;
      _counts = counts;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final total = _counts.values.fold<int>(0, (a, b) => a + b);
    return Scaffold(
      appBar: AppBar(
        title: const Text('闽南乐库'),
        actions: [
          IconButton(
            tooltip: '搜索',
            icon: const Icon(Icons.search),
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SearchPage(repo: widget.repo),
                ),
              );
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: reload,
        child: Column(
          children: [
            _header(total),
            _genreFilter(),
            const Divider(height: 1),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _header(int total) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            '$total',
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w700,
              height: 1.1,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(width: 6),
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              '条曲目',
              style: TextStyle(color: Colors.black.withValues(alpha: 0.5), fontSize: 13),
            ),
          ),
          const Spacer(),
          Text(
            '离线可用',
            style: TextStyle(color: Colors.black.withValues(alpha: 0.35), fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _genreFilter() {
    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          _chip('全部', _genre == null, () {
            setState(() => _genre = null);
            reload();
          }),
          for (final g in Genres.all)
            _chip(
              _counts.containsKey(g) ? '$g ${_counts[g]}' : g,
              _genre == g,
              () {
                setState(() => _genre = g);
                reload();
              },
            ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        showCheckmark: false,
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_tracks.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 80),
          Icon(Icons.library_music_outlined,
              size: 56, color: Colors.black.withValues(alpha: 0.15)),
          const SizedBox(height: 12),
          Center(
            child: Text(
              _genre == null ? '曲库还是空的' : '这个乐种下还没有曲目',
              style: TextStyle(color: Colors.black.withValues(alpha: 0.5)),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              '到「导入」页选择音频文件，填好元数据就能归档',
              style: TextStyle(color: Colors.black.withValues(alpha: 0.35), fontSize: 12),
            ),
          ),
        ],
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: _tracks.length,
      itemBuilder: (_, i) => _trackTile(_tracks[i]),
    );
  }

  Widget _trackTile(Track t) {
    final hasAudio = t.filePath.isNotEmpty;
    final analyzed = t.analysisStatus != 'none';
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Text(
            t.genre.substring(0, 1),
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
        title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              _tag(t.genre),
              if (t.subtype != null) _tag(t.subtype!),
              if (t.men != null && t.men != '待定') _tag(t.men!),
              if (t.instruments.isNotEmpty) _tag(t.instruments.take(3).join('·')),
              if (!hasAudio) _tag('待导入音频', danger: true),
              if (analyzed) _tag('已听辨', ok: true),
            ],
          ),
        ),
        trailing: Icon(Icons.chevron_right, color: Colors.black.withValues(alpha: 0.25)),
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => TrackDetailPage(repo: widget.repo, trackId: t.id!),
            ),
          );
          // 详情页里可能改了元数据 / 跑了听辨，回来刷新
          reload();
        },
      ),
    );
  }

  Widget _tag(String text, {bool danger = false, bool ok = false}) {
    final color = danger
        ? const Color(0xFFB3261E)
        : ok
            ? const Color(0xFF2F6B4F)
            : Colors.black.withValues(alpha: 0.55);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(text, style: TextStyle(fontSize: 11, color: color)),
    );
  }
}
