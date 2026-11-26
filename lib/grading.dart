import 'dart:convert';

const units = <String, (String, double)>{
  '': ('', 1),
  'm': ('L', 1),
  'cm': ('L', .01),
  'mm': ('L', .001),
  'km': ('L', 1000),
  'nm': ('L', 1e-9),
  'kg': ('M', 1),
  'g': ('M', .001),
  'mg': ('M', 1e-6),
  's': ('T', 1),
  'min': ('T', 60),
  'h': ('T', 3600),
  'L': ('V', 1),
  'mL': ('V', .001),
  'A': ('I', 1),
  'mA': ('I', .001),
  'V': ('U', 1),
  'N': ('F', 1),
  'J': ('E', 1),
  'kJ': ('E', 1000),
  'mol': ('n', 1),
  'Pa': ('P', 1),
  'kPa': ('P', 1000),
  'm/s': ('speed', 1),
  'km/h': ('speed', 1 / 3.6),
};
String numeric(String answer, String key) {
  final rub = jsonDecode(key);
  final match = RegExp(
    r'^([+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?)\s*([^\s]*)$',
  ).firstMatch(answer);
  if (match == null) return '검토';
  final u = units[match[2]], target = units[rub['unit'] ?? ''];
  if (u == null || target == null || u.$1 != target.$1) return '검토';
  final got = double.parse(match[1]!) * u.$2 / target.$2;
  final expected = (rub['value'] as num).toDouble(),
      tol = (rub['tolerance'] as num?)?.toDouble() ?? 0;
  if (!got.isFinite || !expected.isFinite || tol < 0) return '검토';
  if ((got - expected).abs() > tol + expected.abs() * 1e-12) return '오답';
  final digits = rub['sigfig'];
  if (digits != null) {
    final mantissa = match[1]!
        .split(RegExp('[eE]'))
        .first
        .replaceFirst(RegExp(r'^[+-]'), '');
    if (!mantissa.contains('.') && mantissa.endsWith('0')) return '검토';
    final significant = mantissa
        .replaceAll('.', '')
        .replaceFirst(RegExp(r'^0+'), '');
    if (significant.isEmpty) return '검토';
    if (significant.length != digits) return '오답';
  }
  return '정답';
}

Map<int, BigInt>? polynomial(String raw) {
  var s = raw.replaceAll(' ', '').replaceAll('−', '-');
  if (s.length > 200 || s.isEmpty) return null;
  final term = RegExp(r'([+-]?)(?:(\d*)\*?x(?:\^(\d+))?|(\d+))');
  final result = <int, BigInt>{};
  var pos = 0;
  while (pos < s.length) {
    final m = term.matchAsPrefix(s, pos);
    if (m == null ||
        (pos > 0 && m[1] == '') ||
        s.substring(pos, m.end).contains('*x') && m[2] == '')
      return null;
    final exponent = m[4] != null ? 0 : int.tryParse(m[3] ?? '1');
    if (exponent == null || exponent > 1000) return null;
    final coefficient =
        BigInt.parse(m[4] ?? (m[2]!.isEmpty ? '1' : m[2]!)) *
        (m[1] == '-' ? -BigInt.one : BigInt.one);
    result[exponent] = (result[exponent] ?? BigInt.zero) + coefficient;
    pos = m.end;
  }
  result.removeWhere((k, v) => v == BigInt.zero);
  return result;
}

String algebra(String answer, String key) {
  final a = polynomial(answer), b = polynomial(key);
  if (a == null || b == null) return '검토';
  return a.length == b.length && b.keys.every((k) => a[k] == b[k])
      ? '정답'
      : '오답';
}
