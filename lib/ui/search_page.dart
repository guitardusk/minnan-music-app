import 'package:flutter/material.dart';

import '../core/theme.dart';

import '../core/taxonomy.dart';
import '../data/track_repository.dart';
import '../models/models.dart';
import 'track_detail_page.dart';

/// P5 搜索页：关键词 + 乐种/管门/乐器筛选。
///
/// 搜索走 SQL LIKE，在曲库规模（几千条以内）完全够用，
/// 不需要引入全文索引。V2 加"哼唱找曲"时再换向量检索。
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.repo});

  final TrackRepository repo;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _ctrl = TextEditingController();
  String? _genre;
  String? _men;
  List<Track> _results = const [];
  bool _searched = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final list = await widget.repo.list(
      keyword: _ctrl.text,
      genre: _genre,
      men: _men,
    );
    if (!mounted) return;
    setState(() {
      _results = list;
      _searched = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _ctrl,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _run(),
          decoration: const InputDecoration(
            hintText: '曲名 / 演奏者 / 乐种 / 管门 / 备注',
            border: InputBorder.none,
            filled: false,
            isDense: true,
          ),
        ),
        actions: [
          IconButton(icon: const Icon(Icons.search), onPressed: _run),
        ],
      ),
      body: Column(
        children: [
          _filters(),
          const Divider(height: 1),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _filters() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          _drop('乐种', _genre, Genres.all, (v) {
            setState(() => _genre = v);
            _run();
          }),
          const SizedBox(width: 8),
          _drop('管门', _men, Men.all, (v) {
            setState(() => _men = v);
            _run();
          }),
        ],
      ),
    );
  }

  Widget _drop(String label, String? value, List<String> items,
      ValueChanged<String?> onChanged) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        border: Border.all(color: AppTheme.ink.withValues(alpha: 0.08)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: value,
          hint: Text(label, style: const TextStyle(fontSize: 12)),
          style: const TextStyle(fontSize: 12, color: AppTheme.ink),
          items: [
            DropdownMenuItem<String?>(value: null, child: Text('全部$label')),
            for (final i in items)
              DropdownMenuItem<String?>(value: i, child: Text(i)),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _body() {
    if (!_searched) {
      return Center(
        child: Text(
          '输入关键词后按搜索\n也可以只选筛选条件，直接看某一类',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: AppTheme.ink.withValues(alpha: 0.4), height: 1.8),
        ),
      );
    }
    if (_results.isEmpty) {
      return Center(
        child: Text('没找到符合条件的曲目',
            style: TextStyle(color: AppTheme.ink.withValues(alpha: 0.5))),
      );
    }
    return ListView.separated(
      itemCount: _results.length,
      separatorBuilder: (_, __) => const Divider(height: 1, indent: 16),
      itemBuilder: (_, i) {
        final t = _results[i];
        return ListTile(
          title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            [t.genre, if (t.men != null) t.men!, if (t.performer != null) t.performer!]
                .join(' · '),
            style: TextStyle(fontSize: 12, color: AppTheme.ink.withValues(alpha: 0.5)),
          ),
          trailing: const Icon(Icons.chevron_right, size: 18),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) =>
                  TrackDetailPage(repo: widget.repo, trackId: t.id!),
            ),
          ),
        );
      },
    );
  }
}
