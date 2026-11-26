import 'package:flutter/material.dart';
import 'store.dart';

const states = {
  '정답': (Color(0xff328052), Icons.check),
  '오답': (Color(0xffb54c37), Icons.close),
  '검토': (Color(0xff94650d), Icons.more_horiz),
  '미응답': (Color(0xff697584), Icons.remove),
  '미학습': (Color(0xffe1e7ed), Icons.circle_outlined),
};
const bands = {
  '개념': ['최하', '하'],
  '기본': ['중하', '중'],
  '실력': ['중상', '상'],
  '심화': ['최상'],
};
String status(RowData q) =>
    states.containsKey(q['latest']) ? q['latest'] : '미학습';

class TypeMap extends StatefulWidget {
  final List<RowData> rows;
  final Widget filters;
  final Set<String> favorites;
  final ValueChanged<RowData> practice;
  final VoidCallback details;
  const TypeMap({
    super.key,
    required this.rows,
    required this.filters,
    required this.favorites,
    required this.practice,
    required this.details,
  });
  @override
  State<TypeMap> createState() => _TypeMapState();
}

class _TypeMapState extends State<TypeMap> {
  String stage = '전체', mark = '전체';
  bool starred = false;
  Future<void> inspect(RowData q) async {
    final solve = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                "${q['unit']} › ${q['topic']}",
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              Text("${q['id']} · 난이도 ${q['level']} · ${status(q)}"),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  q['body'],
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text("정답 ${q['correct']}회 · 오답 ${q['wrong']}회"),
              FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('이 문항 풀기'),
              ),
            ],
          ),
        ),
      ),
    );
    if (solve == true && mounted) widget.practice(q);
  }

  @override
  Widget build(BuildContext context) {
    final eligible = widget.rows
        .where(
          (q) =>
              (stage == '전체' || bands[stage]!.contains(q['level'])) &&
              (!starred || widget.favorites.contains(q['id'])),
        )
        .toList();
    final totals = {for (final s in states.keys) s: 0};
    final groups = <(String, String, String), List<RowData>>{};
    for (final q in eligible) {
      final state = status(q);
      totals[state] = totals[state]! + 1;
      if (mark != '전체' && state != mark) continue;
      (groups[(
                q['subject'] as String,
                q['unit'] as String,
                q['topic'] as String,
              )] ??=
              [])
          .add(q);
    }
    final keys = groups.keys.toList()
      ..sort((a, b) {
        final first = a.$1.compareTo(b.$1);
        if (first != 0) return first;
        final second = a.$2.compareTo(b.$2);
        return second != 0 ? second : a.$3.compareTo(b.$3);
      });
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '유형분석',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            TextButton(onPressed: widget.details, child: const Text('성적 추이 ›')),
          ],
        ),
        widget.filters,
        Wrap(
          spacing: 6,
          children: [
            for (final s in ['전체', ...bands.keys])
              ChoiceChip(
                label: Text(s),
                selected: stage == s,
                onSelected: (_) => setState(() => stage = s),
              ),
            FilterChip(
              label: const Text('즐겨찾기'),
              selected: starred,
              onSelected: (v) => setState(() => starred = v),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text('최근 제출 결과 · ${eligible.length}문항'),
        const SizedBox(height: 6),
        if (eligible.isNotEmpty)
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 15,
              child: Row(
                children: [
                  for (final e in totals.entries)
                    if (e.value > 0)
                      Expanded(
                        flex: e.value,
                        child: ColoredBox(
                          color: states[e.key]!.$1,
                          child: const SizedBox.expand(),
                        ),
                      ),
                ],
              ),
            ),
          ),
        Wrap(
          spacing: 6,
          children: [
            for (final e in totals.entries)
              FilterChip(
                avatar: Icon(states[e.key]!.$2, size: 16),
                label: Text('${e.key} ${e.value}'),
                selected: mark == e.key,
                onSelected: (v) => setState(() => mark = v ? e.key : '전체'),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (keys.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text('이 조건에 해당하는 문항이 없습니다.'),
          ),
      ],
    );
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: 1 + keys.length,
      itemBuilder: (context, index) {
        if (index == 0) return header;
        final key = keys[index - 1], list = groups[key]!;
        final first =
            index == 1 ||
            keys[index - 2].$2 != key.$2 ||
            keys[index - 2].$1 != key.$1;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (first)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  '${key.$1}  /  ${key.$2}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            Card(
              margin: const EdgeInsets.symmetric(vertical: 7),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${key.$3}  ·  ${list.length}문항',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    for (final band in bands.entries)
                      if (list.any((q) => band.value.contains(q['level'])))
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(width: 42, child: Text(band.key)),
                              Expanded(
                                child: Wrap(
                                  spacing: 3,
                                  runSpacing: 4,
                                  children: [
                                    for (final q in list.where(
                                      (q) => band.value.contains(q['level']),
                                    ))
                                      Semantics(
                                        button: true,
                                        label: "${q['id']} ${status(q)}",
                                        child: Tooltip(
                                          message: "${q['id']} · ${status(q)}",
                                          child: InkWell(
                                            onTap: () => inspect(q),
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                            child: Container(
                                              width: 34,
                                              height: 34,
                                              decoration: BoxDecoration(
                                                color: states[status(q)]!.$1,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Icon(
                                                widget.favorites.contains(
                                                      q['id'],
                                                    )
                                                    ? Icons.star
                                                    : states[status(q)]!.$2,
                                                color: status(q) == '미학습'
                                                    ? const Color(0xff546373)
                                                    : Colors.white,
                                                size: 18,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
