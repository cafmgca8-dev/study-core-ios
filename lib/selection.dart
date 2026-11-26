import 'dart:math';
import 'store.dart';

List<String> selectExam(
  List<RowData> pool,
  int count,
  Map<String, int> quotas,
  int? choices, {
  bool adaptive = false,
}) {
  if (count < 1 || count > pool.length)
    throw FormatException('가능한 문항은 ${pool.length}개입니다. 전체 문항 수를 조정하세요.');
  if (choices != null && (choices < 0 || choices > count))
    throw const FormatException('객관식 수를 확인하세요.');
  final grouped = quotas.isEmpty ? {'전체': count} : quotas;
  if (grouped.values.fold(0, (a, b) => a + b) != count ||
      grouped.values.any((v) => v < 0))
    throw const FormatException('난이도별 수의 합이 전체 문항 수와 같아야 합니다.');
  final ranked = pool.toList()..shuffle();
  if (adaptive) {
    double weight(RowData r) {
      final correct = r['correct'] as int,
          wrong = r['wrong'] as int,
          tries = correct + wrong;
      final rate = tries == 0 ? 0.5 : correct / tries;
      final target = rate < .5
          ? 1
          : rate > .8
          ? 5
          : 3;
      return (wrong > 0 ? 2.0 : 0.0) +
          (tries == 0 ? 1.5 : 0.0) -
          (target - levels.indexOf(r['level'])).abs() * .35 -
          rate;
    }

    ranked.sort((a, b) => weight(b).compareTo(weight(a)));
  }
  final groups = <String, List<RowData>>{},
      mins = <String, int>{},
      maxs = <String, int>{};
  for (final e in grouped.entries) {
    final g = ranked
        .where((r) => e.key == '전체' || r['level'] == e.key)
        .toList();
    if (g.length < e.value)
      throw FormatException('${e.key} 난이도에서 가능한 문항은 ${g.length}개입니다.');
    final mc = g.where((r) => r['kind'] == 'choice').length;
    groups[e.key] = g;
    mins[e.key] = max(0, e.value - (g.length - mc));
    maxs[e.key] = min(mc, e.value);
  }
  final lo = mins.values.fold(0, (a, b) => a + b),
      hi = maxs.values.fold(0, (a, b) => a + b);
  if (choices != null && (choices < lo || choices > hi))
    throw FormatException('이 난이도 구성에서는 객관식을 $lo~$hi개 선택할 수 있습니다.');
  final result = <String>[];
  var surplus = (choices ?? lo) - lo;
  for (final e in grouped.entries) {
    final group = groups[e.key]!;
    if (choices == null) {
      result.addAll(group.take(e.value).map((r) => r['id'] as String));
      continue;
    }
    final extra = min(surplus, maxs[e.key]! - mins[e.key]!);
    surplus -= extra;
    final n = mins[e.key]! + extra;
    result.addAll(
      group
          .where((r) => r['kind'] == 'choice')
          .take(n)
          .map((r) => r['id'] as String),
    );
    result.addAll(
      group
          .where((r) => r['kind'] != 'choice')
          .take(e.value - n)
          .map((r) => r['id'] as String),
    );
  }
  return result..shuffle();
}
