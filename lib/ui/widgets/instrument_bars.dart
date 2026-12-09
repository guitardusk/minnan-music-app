import 'package:flutter/material.dart';

import '../../models/models.dart';

/// 乐器识别结果条形图 + 判定依据。
///
/// 设计上刻意把"依据"也显示出来：用户能判断这个结果可不可信，
/// 而不是盲信一个百分数。V1 用规则判定，透明度比准确率更重要。
class InstrumentBars extends StatelessWidget {
  const InstrumentBars({super.key, required this.items});

  final List<InstrumentScore> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Text('未能识别出乐器（可能是单音、噪声或极短片段）'),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        for (final it in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 78,
                      child: Text(it.name,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: it.score.clamp(0.0, 1.0),
                          minHeight: 8,
                          backgroundColor: Colors.black.withValues(alpha: 0.06),
                          valueColor: AlwaysStoppedAnimation(
                            it.score >= 0.6
                                ? scheme.primary
                                : it.score >= 0.35
                                    ? scheme.tertiary
                                    : Colors.black26,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 44,
                      child: Text(
                        '${(it.score * 100).round()}%',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.black.withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                  ],
                ),
                if (it.evidence.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 78, top: 3),
                    child: Text(
                      it.evidence,
                      style: TextStyle(
                          fontSize: 11, color: Colors.black.withValues(alpha: 0.45)),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
