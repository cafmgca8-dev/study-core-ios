import 'package:flutter/material.dart';
import 'store.dart';

class ReviewCalendar extends StatefulWidget {
  final Store db;
  final Future<void> Function(String) open;
  const ReviewCalendar({super.key, required this.db, required this.open});
  @override
  State<ReviewCalendar> createState() => _ReviewCalendarState();
}

class _ReviewCalendarState extends State<ReviewCalendar> {
  DateTime day = DateUtils.dateOnly(DateTime.now());
  List<RowData> entries = [];
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final rows = await widget.db.rows(
      "SELECT i.qid,i.mark,e.created,q.topic FROM items i JOIN exams e ON e.id=i.exam JOIN q ON q.id=i.qid WHERE mark IN ('정답','오답') ORDER BY e.created,i.pos",
    );
    final overrides = {
      for (final r in await widget.db.rows(
        "SELECT id,value FROM prefs WHERE id LIKE 'review-date:%'",
      ))
        r['id']: r['value'],
    };
    final result = <String, RowData>{};
    for (final r in rows) {
      final id = r['qid'] as String;
      final old = result[id];
      if (old == null && r['mark'] != '오답') continue;
      final stage = r['mark'] == '오답'
          ? 0
          : ((old!['stage'] as int) + 1).clamp(0, 4);
      final learned = DateTime.parse(r['created']);
      final due = DateUtils.dateOnly(
        learned,
      ).add(Duration(days: [1, 3, 7, 14, 30][stage]));
      result[id] = {...r, 'stage': stage, 'due': due};
    }
    for (final r in result.values) {
      final raw = overrides["review-date:${r['qid']}:${r['created']}"];
      if (raw != null) r['due'] = DateTime.parse(raw);
    }
    if (mounted)
      setState(
        () =>
            entries = result.values.toList()
              ..sort((a, b) => (a['due'] as DateTime).compareTo(b['due'])),
      );
  }

  @override
  Widget build(context) {
    final list = entries
        .where((e) => !(e['due'] as DateTime).isAfter(day))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('복습 캘린더')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          CalendarDatePicker(
            initialDate: day,
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
            onDateChanged: (d) => setState(() => day = d),
          ),
          Text(
            '선택일까지 복습할 문제 · ${list.length}문항',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Text(
            '첫 오답은 1일 후에, 이후 맞히면 3·7·14·30일 간격으로 복습합니다. 다시 틀리면 1일부터 시작합니다.',
          ),
          for (final r in list)
            ListTile(
              title: Text("${r['qid']} · ${r['topic']}"),
              subtitle: Text("복습일 ${r['due'].toString().split(' ').first}"),
              onTap: () async {
                await widget.open(
                  await widget.db.exam("예정 복습 · ${r['qid']}", [r['qid']]),
                );
                await load();
              },
              trailing: IconButton(
                tooltip: '복습일 변경',
                icon: const Icon(Icons.edit_calendar),
                onPressed: () async {
                  final pick = await showDatePicker(
                    context: context,
                    initialDate: r['due'],
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (pick != null) {
                    await widget.db.setPref(
                      "review-date:${r['qid']}:${r['created']}",
                      pick.toIso8601String(),
                    );
                    await load();
                  }
                },
              ),
            ),
        ],
      ),
    );
  }
}
