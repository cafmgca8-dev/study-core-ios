import 'dart:math';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'store.dart';

class ProgressDetails extends StatefulWidget {
  final Store db;
  const ProgressDetails({super.key, required this.db});
  @override
  State<ProgressDetails> createState() => _ProgressDetailsState();
}

class _ProgressDetailsState extends State<ProgressDetails> {
  String group = '소단원';
  List<RowData> attempts = [];
  @override
  void initState() {
    super.initState();
    widget.db
        .rows(
          'SELECT i.*,e.created,q.level,q.topic,q.subject FROM items i JOIN exams e ON e.id=i.exam JOIN q ON q.id=i.qid WHERE e.submitted=1 ORDER BY e.created,pos',
        )
        .then((r) {
          if (mounted) setState(() => attempts = r);
        });
  }

  @override
  Widget build(context) {
    final groups = <String, List<RowData>>{},
        days = <String, int>{},
        reasons = <String, int>{},
        scores = <double>[];
    final exams = <String, List<int>>{};
    int totalSec = 0;
    for (final r in attempts) {
      final day = r['created'].toString().split('T').first;
      days.update(day, (n) => n + 1, ifAbsent: () => 1);
      totalSec += r['seconds'] as int;
      if (r['mark'] == '오답') {
        final reason = r['reason'] == '' ? '미기록' : r['reason'] as String;
        reasons.update(reason, (n) => n + 1, ifAbsent: () => 1);
      }
      if (!['정답', '오답'].contains(r['mark'])) continue;
      final label =
          r[{'과목': 'subject', '소단원': 'topic', '난이도': 'level'}[group]] as String;
      (groups[label] ??= []).add(r);
      final score = exams.putIfAbsent(r['exam'], () => [0, 0]);
      score[1]++;
      if (r['mark'] == '정답') score[0]++;
    }
    scores.addAll(exams.values.map((v) => 100 * v[0] / v[1]));
    final summary = <RowData>[];
    for (final e in groups.entries) {
      final g = e.value;
      final recent = g.reversed.take(5).toList();
      double rate(List<RowData> a) =>
          a.where((r) => r['mark'] == '정답').length / a.length;
      final weighted =
          g.fold<double>(
            0,
            (v, r) =>
                v + (r['mark'] == '정답' ? levels.indexOf(r['level']) + 1 : 0),
          ) /
          g.fold<int>(0, (v, r) => v + levels.indexOf(r['level']) + 1);
      final seen = <String>{};
      final retries = <RowData>[];
      for (final r in g) {
        if (!seen.add(r['qid'])) retries.add(r);
      }
      final mastery =
          100 *
          (.35 * rate(g) +
              .3 * rate(recent) +
              .2 * weighted +
              .15 * (retries.isEmpty ? rate(g) : rate(retries)));
      summary.add({
        'label': e.key,
        'n': g.length,
        'ok': rate(g),
        'score': mastery,
        'repeat': retries.isEmpty ? null : rate(retries),
      });
    }
    summary.sort((a, b) => (a['score'] as double).compareTo(b['score']));
    final timeline = [
      for (var i = 27; i >= 0; i--)
        DateUtils.dateOnly(DateTime.now()).subtract(Duration(days: i)),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('학습 기록 상세')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Text('최근 28일', style: Theme.of(context).textTheme.titleLarge),
          Text('전체 제출 ${attempts.length}문항 · 기록한 풀이 시간 ${totalSec ~/ 60}분'),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final d in timeline)
                Tooltip(
                  message:
                      "${d.month}/${d.day} · ${days[d.toIso8601String().split('T').first] ?? 0}문항",
                  child: Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      color: Colors.blue.withAlpha(
                        min(
                          255,
                          22 +
                              20 *
                                  (days[d.toIso8601String().split('T').first] ??
                                      0),
                        ),
                      ),
                    ),
                    child: Text(
                      '${d.day}',
                      style: const TextStyle(fontSize: 10),
                    ),
                  ),
                ),
            ],
          ),
          if (scores.length > 1) ...[
            const SizedBox(height: 20),
            const Text('시험지별 정답률 · 오래된 순서'),
            SizedBox(
              height: 150,
              child: LineChart(
                LineChartData(
                  minY: 0,
                  maxY: 100,
                  titlesData: const FlTitlesData(show: false),
                  lineBarsData: [
                    LineChartBarData(
                      spots: [
                        for (final (i, v) in scores.indexed)
                          FlSpot(i.toDouble(), v),
                      ],
                      isCurved: false,
                      dotData: const FlDotData(show: true),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          SegmentedButton<String>(
            segments: [
              for (final g in ['과목', '소단원', '난이도'])
                ButtonSegment(value: g, label: Text(g)),
            ],
            selected: {group},
            onSelectionChanged: (s) => setState(() => group = s.first),
          ),
          const SizedBox(height: 8),
          const Text(
            '숙련도 = 누적 정답률 35% + 최근 5회 정답률 30% + 난이도 가중 정답률 20% + 재시도 정답률 15%. 재시도가 없으면 누적 정답률을 사용합니다. 3회 미만은 데이터 부족입니다.',
          ),
          if (summary.isEmpty) const Text('채점이 끝난 기록이 없습니다.'),
          for (final s in summary)
            ListTile(
              title: Text(s['label']),
              subtitle: Text(
                "${s['n']}회 · 정답률 ${(100 * s['ok']).round()}%${s['repeat'] == null ? '' : ' · 재시도 정답률 ${(100 * s['repeat']).round()}%'}",
              ),
              trailing: Text(
                s['n'] < 3
                    ? '데이터 부족'
                    : "${(s['score'] as double).round()} / 100",
              ),
            ),
          const Divider(),
          const Text('오답 원인'),
          for (final e in reasons.entries)
            ListTile(title: Text(e.key), trailing: Text('${e.value}회')),
        ],
      ),
    );
  }
}
