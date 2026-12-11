import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/almanac.dart';
import '../../core/genre_art.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import 'paper_texture.dart';
import 'seal_stamp.dart';

/// 分享卡片：把一首曲子做成一张可以直接发出去的图。
///
/// 为什么不做成截图：
/// 截图会带上界面 UI（底部栏、按钮），发出去像"随手拍的手机截图"；
/// 单独排一张卡片，才有"我做了个东西想给你看"的分量。
///
/// 用 RepaintBoundary 把卡片渲染成 3 倍图（约 1020px 宽），
/// 微信里点开是清晰的。
class ShareCard extends StatelessWidget {
  const ShareCard({super.key, required this.track, this.result});

  final Track track;
  final AnalysisResult? result;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Container(
      width: 340,
      decoration: BoxDecoration(
        color: AppTheme.paper,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Stack(
        children: [
          // 纸纹
          const Positioned.fill(child: PaperTexture(density: 1.4)),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ---- 顶部配图 ----
              ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(6)),
                child: SizedBox(
                  height: 132,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(GenreArt.of(track.genre),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              Container(color: AppTheme.paperDeep)),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              AppTheme.ink.withValues(alpha: 0.55),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 14,
                        bottom: 10,
                        child: Text(
                          track.genre,
                          style: const TextStyle(
                            fontSize: 10,
                            letterSpacing: 2.4,
                            color: Color(0xFFFDF7EC),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ---- 曲名 ----
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
                child: Text(
                  track.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'MaShanZheng',
                    fontSize: 27,
                    height: 1.3,
                    color: AppTheme.ink,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
                child: Text(
                  [
                    if (track.subtype != null) track.subtype!,
                    if (track.men != null && track.men != '待定') track.men!,
                    if (track.performer != null && track.performer!.isNotEmpty)
                      track.performer!,
                  ].join(' · '),
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 0.6,
                    color: AppTheme.inkSoft.withValues(alpha: 0.95),
                  ),
                ),
              ),

              const SizedBox(height: 14),
              _rule(),

              // ---- 判定结果 / 编制 ----
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                child: result != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              _pill('主音 ${result!.tonic}', AppTheme.cinnabar),
                              const SizedBox(width: 6),
                              _pill(result!.scaleType, AppTheme.indigo),
                              const SizedBox(width: 6),
                              _pill('${result!.tempo.toStringAsFixed(0)} BPM',
                                  AppTheme.jade),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            '听辨：${result!.instruments.take(3).map((e) => '${e.name} ${(e.score * 100).round()}%').join(' · ')}',
                            style: TextStyle(
                              fontSize: 10,
                              height: 1.6,
                              color: AppTheme.inkSoft.withValues(alpha: 0.9),
                            ),
                          ),
                        ],
                      )
                    : Text(
                        track.instruments.isEmpty
                            ? '编制未填'
                            : track.instruments.join(' · '),
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.6,
                          color: AppTheme.inkSoft.withValues(alpha: 0.95),
                        ),
                      ),
              ),

              const SizedBox(height: 18),
              _rule(),

              // ---- 落款 ----
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            Almanac.colophon(now),
                            style: TextStyle(
                              fontFamily: 'MaShanZheng',
                              fontSize: 12,
                              letterSpacing: 1.4,
                              color: AppTheme.ink.withValues(alpha: 0.45),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Container(width: 10, height: 1,
                                  color: AppTheme.cinnabar
                                      .withValues(alpha: 0.4)),
                              const SizedBox(width: 6),
                              Text(
                                '闽南乐库 · 听见闽南',
                                style: TextStyle(
                                  fontSize: 9,
                                  letterSpacing: 1.2,
                                  color: AppTheme.ink.withValues(alpha: 0.35),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    SealStamp(
                      text: result == null ? '藏' : '听',
                      size: 38,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _rule() => Container(
        height: 1,
        margin: const EdgeInsets.symmetric(horizontal: 18),
        color: AppTheme.ink.withValues(alpha: 0.08),
      );

  Widget _pill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(text,
          style: TextStyle(fontSize: 9.5, color: color, letterSpacing: 0.4)),
    );
  }
}

/// 把卡片渲染成 PNG 并调起系统分享。
///
/// pixelRatio 用 3：340 逻辑宽 → 1020 实际宽，
/// 在微信里点开原图是清楚的，又不至于像 4 倍那样动辄几 MB。
Future<void> captureAndShareCard(
  GlobalKey boundaryKey,
  String fileBaseName,
) async {
  final ctx = boundaryKey.currentContext;
  if (ctx == null) return;
  final boundary = ctx.findRenderObject() as RenderRepaintBoundary?;
  if (boundary == null) return;

  final ui.Image image = await boundary.toImage(pixelRatio: 3);
  final ByteData? data = await image.toByteData(format: ui.ImageByteFormat.png);
  if (data == null) return;

  final dir = await getTemporaryDirectory();
  final safe = fileBaseName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  final file =
      File(p.join(dir.path, '闽南乐库_$safe.png'));
  await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
  await Share.shareXFiles([XFile(file.path)], subject: fileBaseName);
}
