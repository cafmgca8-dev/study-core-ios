import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:csv/csv.dart';
import 'type_map.dart';
import 'store.dart';
import 'workbook.dart';
import 'editor.dart';
import 'crop.dart';
import 'xlsx.dart';
import 'sync.dart';
import 'selection.dart';
import 'calendar.dart';
import 'progress.dart';

final database = FutureProvider<Store>((ref) => Store.open());
final dark = StateProvider<bool?>((ref) => null);
void main() => runApp(const ProviderScope(child: App()));

class App extends ConsumerWidget {
  const App({super.key});
  @override
  Widget build(context, ref) {
    final db = ref.watch(database);
    ThemeData palette(Brightness b) => ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xff254ea8),
        brightness: b,
      ),
    );
    return MaterialApp(
      title: 'STUDY CORE',
      locale: const Locale('ko', 'KR'),
      supportedLocales: const [Locale('ko', 'KR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
      theme: palette(Brightness.light),
      darkTheme: palette(Brightness.dark),
      themeMode: switch (ref.watch(dark)) {
        true => ThemeMode.dark,
        false => ThemeMode.light,
        null => ThemeMode.system,
      },
      home: db.when(
        data: (s) => Home(db: s),
        loading: () =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
        error: (e, _) =>
            Scaffold(body: Center(child: Text('데이터를 열 수 없습니다. $e'))),
      ),
    );
  }
}

Future<void> saveBytes(String name, Uint8List bytes) async {
  await FilePicker.platform.saveFile(
    dialogTitle: '내보내기',
    fileName: name,
    bytes: bytes,
  );
}

class Home extends ConsumerStatefulWidget {
  final Store db;
  const Home({super.key, required this.db});
  @override
  ConsumerState<Home> createState() => _HomeState();
}

class _HomeState extends ConsumerState<Home> {
  Store get db => widget.db;
  int tab = 0, count = 10;
  bool loading = true;
  Object? loadError;
  String school = '전체', unit = '전체';
  String subject = '전체', level = '전체', topic = '전체', mode = '무작위', search = '';
  bool stars = false, excludeCorrect = false;
  String quotaText = '', choiceText = '', timeText = '';
  List<RowData> bank = [], exams = [], stats = [], wrongs = [];
  Set<String> fav = {};
  final names = ['홈', '문제은행', '학습', '분석', '설정'];
  final icons = [
    Icons.home_outlined,
    Icons.library_books_outlined,
    Icons.edit_note,
    Icons.bar_chart,
    Icons.settings_outlined,
  ];
  @override
  void initState() {
    super.initState();
    refresh();
    db.pref('dark').then((v) {
      if (mounted && v.isNotEmpty) ref.read(dark.notifier).state = v == 'true';
    });
  }

  Future<void> refresh() async {
    try {
      final bankRows = await db.rows(
        "SELECT q.source,q.page,g.value AS grade,q.id,q.subject,q.unit,q.topic,q.level,q.body,q.kind,(SELECT i.mark FROM items i JOIN exams e ON e.id=i.exam WHERE i.qid=q.id AND e.submitted=1 ORDER BY e.created DESC,e.id DESC LIMIT 1) AS latest, (SELECT count(*) FROM items i WHERE i.qid=q.id AND mark!='') AS attempts,(SELECT count(*) FROM items i WHERE i.qid=q.id AND mark='오답') AS wrong,(SELECT count(*) FROM items i WHERE i.qid=q.id AND mark='정답') AS correct FROM q LEFT JOIN prefs g ON g.id='grade:' || q.id ORDER BY q.id",
      );
      final history = await db.rows(
        "SELECT e.*,count(*) AS n,sum(i.mark='정답') AS score FROM exams e JOIN items i ON i.exam=e.id GROUP BY e.id ORDER BY created DESC",
      );
      final metrics = await db.rows(
        "SELECT topic,subject,count(*) AS n,sum(mark='정답') AS ok,avg(seconds) AS sec FROM items JOIN q ON q.id=qid WHERE mark IN ('정답','오답') GROUP BY subject,topic ORDER BY 1.0*sum(mark='정답')/count(*)",
      );
      final misses = await db.rows(
        "SELECT i.*,q.subject,q.topic FROM items i JOIN q ON q.id=qid WHERE mark='오답' ORDER BY due",
      );
      final liked = (await db.rows(
        "SELECT id FROM prefs WHERE id LIKE 'star:%' AND value='1'",
      )).map((r) => (r['id'] as String).substring(5)).toSet();
      if (mounted)
        setState(() {
          bank = [
            for (final r in bankRows) {...r, 'grade': schoolGrade(r)},
          ];
          if (!options(bank, 'grade').contains(school)) school = '전체';
          if (!options(bySchool, 'subject').contains(subject)) subject = '전체';
          if (!options(bySubject, 'unit').contains(unit)) unit = '전체';
          if (!options(byUnit, 'topic').contains(topic)) topic = '전체';
          loading = false;
          loadError = null;
          exams = history;
          stats = metrics;
          wrongs = misses;
          fav = liked;
        });
    } catch (e) {
      if (mounted)
        setState(() {
          loadError = e;
          loading = false;
        });
    }
  }

  void msg(Object m) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$m')));
  }

  Future<void> open(String id, {int index = 0}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Workbook(db: db, id: id, index: index),
      ),
    );
    await refresh();
  }

  Future<void> start(List<RowData> pool, String title, {int? amount}) async {
    final list = pool.toList();
    list.shuffle();
    if (amount != null && list.length < amount) {
      msg('조건에 맞는 문항은 ${list.length}개입니다. 문항 수나 조건을 조정하세요.');
      return;
    }
    if (list.isEmpty) {
      msg('해당 문항이 없습니다.');
      return;
    }
    await open(
      await db.exam(
        title,
        list.take(amount ?? list.length).map((r) => r['id'] as String).toList(),
      ),
    );
  }

  List<String> options(Iterable<RowData> rows, String column) => [
    '전체',
    ...(rows
        .map((r) => r[column] as String)
        .where((s) => s.isNotEmpty && s != '전체')
        .toSet()
        .toList()
      ..sort()),
  ];
  Iterable<RowData> get bySchool =>
      bank.where((r) => school == '전체' || school == r['grade']);
  Iterable<RowData> get bySubject =>
      bySchool.where((r) => subject == '전체' || subject == r['subject']);
  Iterable<RowData> get byUnit =>
      bySubject.where((r) => unit == '전체' || unit == r['unit']);
  List<RowData> get filtered => byUnit
      .where(
        (r) =>
            (topic == '전체' || topic == r['topic']) &&
            (level == '전체' || level == r['level']),
      )
      .toList();
  Widget section(String s) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(s, style: Theme.of(context).textTheme.titleLarge),
  );
  Widget select(
    String caption,
    String value,
    List<String> values,
    ValueChanged<String> on,
  ) => DropdownButtonFormField<String>(
    key: ValueKey(caption + value),
    isExpanded: true,
    value: values.contains(value) ? value : values.first,
    decoration: InputDecoration(labelText: caption),
    items: values
        .map(
          (v) => DropdownMenuItem(
            value: v,
            child: Text(v, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        )
        .toList(),
    onChanged: (v) => setState(() => on(v!)),
  );
  Widget filters() => Wrap(
    runSpacing: 6,
    spacing: 12,
    children: [
      SizedBox(
        width: 110,
        child: select('학년', school, options(bank, 'grade'), (v) {
          school = v;
          subject = unit = topic = '전체';
        }),
      ),
      SizedBox(
        width: 125,
        child: select('과목', subject, options(bySchool, 'subject'), (v) {
          subject = v;
          unit = topic = '전체';
        }),
      ),
      SizedBox(
        width: 170,
        child: select('대단원', unit, options(bySubject, 'unit'), (v) {
          unit = v;
          topic = '전체';
        }),
      ),
      SizedBox(
        width: 180,
        child: select('소단원', topic, options(byUnit, 'topic'), (v) => topic = v),
      ),
      SizedBox(
        width: 105,
        child: select('난이도', level, ['전체', ...levels], (v) => level = v),
      ),
    ],
  );
  Widget historyTile(RowData e) => ListTile(
    leading: Icon(e['submitted'] == 0 ? Icons.edit : Icons.fact_check_outlined),
    title: Text(e['title']),
    subtitle: Text('${e['created'].toString().substring(0, 10)} · ${e['n']}문항'),
    trailing: Text(e['submitted'] == 0 ? '이어 풀기' : '결과 보기'),
    onTap: () => open(e['id']),
  );
  Widget dashboard() => ListView(
    padding: const EdgeInsets.all(22),
    children: [
      Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: const Color(0xff10284a),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '나의 학습실',
              style: TextStyle(
                color: Colors.white,
                fontSize: 30,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '문제은행 ${bank.length}문항   ·   제출한 시험지 ${exams.where((e) => e['submitted'] == 1).length}개',
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              icon: const Icon(Icons.add),
              onPressed: () => setState(() => tab = 2),
              label: const Text('시험지 만들기'),
            ),
          ],
        ),
      ),
      section('최근 시험지'),
      if (exams.isEmpty) const Text('첫 시험지를 만들면 여기에서 이어 풀 수 있어요.'),
      ...exams.take(4).map(historyTile),
      section('오답 복습'),
      ListTile(
        leading: const Icon(Icons.calendar_month_outlined),
        title: const Text('복습 캘린더'),
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ReviewCalendar(db: db, open: (id) => open(id)),
            ),
          );
          await refresh();
        },
      ),
      if (wrongs.isEmpty) const Text('채점한 오답이 여기에 쌓입니다.'),
      for (final w in wrongs.take(30))
        ListTile(
          title: Text("${w['qid']} · ${w['topic']}"),
          subtitle: Text("복습 예정 ${w['due'].toString().split('T').first}"),
          onTap: () => open(w['exam'], index: w['pos']),
        ),
    ],
  );
  Future<void> edit([String? id]) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Editor(db: db, id: id),
      ),
    );
    await refresh();
  }

  Widget bankView() {
    final list = filtered
        .where(
          (r) =>
              (!stars || fav.contains(r['id'])) &&
              "${r['id']} ${r['topic']} ${r['body']}".contains(search),
        )
        .toList();
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: '번호 · 개념 · 본문 검색',
                  ),
                  onChanged: (s) => setState(() => search = s),
                ),
                filters(),
                Wrap(
                  spacing: 8,
                  children: [
                    FilterChip(
                      label: const Text('즐겨찾기'),
                      selected: stars,
                      onSelected: (v) => setState(() => stars = v),
                    ),
                    TextButton(
                      onPressed: () => edit(),
                      child: const Text('직접 등록'),
                    ),
                    TextButton(
                      onPressed: importFile,
                      child: const Text('파일 가져오기'),
                    ),
                    Text('${list.length}문항'),
                  ],
                ),
              ],
            ),
          ),
        ),
        SliverList.builder(
          itemCount: list.length,
          itemBuilder: (_, i) {
            final r = list[i];
            return ListTile(
              title: Text(
                r['body'],
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text("${r['id']} · ${r['topic']} · ${r['level']}"),
              onTap: () => edit(r['id']),
              trailing: IconButton(
                icon: Icon(
                  fav.contains(r['id']) ? Icons.star : Icons.star_border,
                ),
                onPressed: () async {
                  await db.setPref(
                    "star:${r['id']}",
                    fav.contains(r['id']) ? '0' : '1',
                  );
                  await refresh();
                },
              ),
            );
          },
        ),
      ],
    );
  }

  Future<void> importFile() async {
    try {
      final f = (await FilePicker.platform.pickFiles(
        withData: true,
        type: FileType.custom,
        allowedExtensions: [
          'xlsx',
          'pdf',
          'json',
          'csv',
          'txt',
          'png',
          'jpg',
          'jpeg',
        ],
      ))?.files.single;
      if (f == null) return;
      if (f.extension?.toLowerCase() == 'xlsx') {
        final incoming = readExcel(f.bytes!);
        await db.transaction(() async {
          for (final r in incoming) {
            await insertQuestion(db, r, source: f.name);
          }
        });
        await refresh();
        msg('${incoming.length}문항을 가져왔습니다.');
        return;
      }
      if (f.extension?.toLowerCase() == 'pdf') {
        if (!mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ExtractPage(db: db, path: f.path!, name: f.name),
          ),
        );
        await refresh();
        return;
      }
      if (['png', 'jpg', 'jpeg', 'txt'].contains(f.extension?.toLowerCase())) {
        if (!mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => Editor(
              db: db,
              image: f.extension == 'txt' ? null : f.bytes,
              text: f.extension == 'txt' ? utf8.decode(f.bytes!) : '',
              source: f.name,
            ),
          ),
        );
        await refresh();
        return;
      }
      final raw = utf8.decode(f.bytes!).replaceFirst('\uFEFF', '');
      final List data;
      if (f.extension?.toLowerCase() == 'csv') {
        final rows = const CsvToListConverter(
          shouldParseNumbers: false,
        ).convert(raw.replaceAll('\r\n', '\n'), eol: '\n');
        data = [
          for (final r in rows.skip(1))
            Map.fromIterables(rows.first.cast<String>(), r),
        ];
      } else {
        data = jsonDecode(raw) as List;
      }
      await db.transaction(() async {
        for (final entry in data) {
          await insertQuestion(
            db,
            Map<String, dynamic>.from(entry),
            source: f.name,
          );
        }
      });
      await refresh();
      msg('${data.length}문항을 가져왔습니다.');
    } catch (e) {
      msg('가져오기 실패 · $e');
    }
  }

  Widget learn() {
    var pool = filtered
        .where((r) => !excludeCorrect || r['correct'] == 0)
        .toList();
    if (mode == '미학습') pool = pool.where((r) => r['attempts'] == 0).toList();
    if (mode == '오답') pool = pool.where((r) => r['wrong'] > 0).toList();
    if (mode == '취약 유형') {
      final weak = stats.where((s) => s['n'] >= 3 && s['ok'] / s['n'] < .7);
      pool = pool
          .where(
            (r) => weak.any(
              (s) => s['topic'] == r['topic'] && s['subject'] == r['subject'],
            ),
          )
          .toList();
    }
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        section('맞춤형 시험지'),
        filters(),
        select('출제할 문제', mode, [
          '무작위',
          '미학습',
          '오답',
          '취약 유형',
          '적응형',
        ], (v) => mode = v),
        TextFormField(
          initialValue: '$count',
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: '문항 수'),
          onChanged: (v) => count = int.tryParse(v) ?? 0,
        ),
        ExpansionTile(
          title: const Text('세부 출제 조건'),
          children: [
            SwitchListTile(
              title: const Text('이미 맞힌 문항 제외'),
              value: excludeCorrect,
              onChanged: (v) => setState(() => excludeCorrect = v),
            ),
            TextFormField(
              initialValue: quotaText,
              decoration: const InputDecoration(
                labelText: '난이도별 문항 수 (선택)',
                hintText: '예: 하=3,중=5,상=2',
              ),
              onChanged: (v) => quotaText = v,
            ),
            TextFormField(
              initialValue: choiceText,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: '객관식 문항 수 (공란은 자유 구성)',
              ),
              onChanged: (v) => choiceText = v,
            ),
            TextFormField(
              initialValue: timeText,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: '제한 시간 (분, 공란은 무제한)',
              ),
              onChanged: (v) => timeText = v,
            ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () async {
            try {
              final quotas = <String, int>{};
              for (final bit
                  in quotaText.split(',').where((s) => s.trim().isNotEmpty)) {
                final pair = bit.split('=');
                if (pair.length != 2 || !levels.contains(pair.first.trim()))
                  throw const FormatException('난이도별 수의 형식을 확인하세요.');
                quotas[pair.first.trim()] = int.parse(pair.last.trim());
              }
              final ids = selectExam(
                pool,
                count,
                quotas,
                choiceText.trim().isEmpty ? null : int.parse(choiceText.trim()),
                adaptive: mode == '적응형',
              );
              final minutes = timeText.trim().isEmpty
                  ? 0
                  : int.parse(timeText.trim());
              if (minutes < 0 || minutes > 1440)
                throw const FormatException('시험 시간은 1~1440분입니다.');
              final id = await db.exam(
                '${subject == '전체' ? '통합' : subject} · $mode',
                ids,
                minutes: minutes,
              );
              await open(id);
            } catch (e) {
              msg(e);
            }
          },
          icon: const Icon(Icons.draw_outlined),
          label: Text('시험지 생성 · 후보 ${pool.length}문항'),
        ),
        section('시험지 보관함'),
        ...exams.map(historyTile),
      ],
    );
  }

  Widget analytics() => TypeMap(
    rows: filtered,
    filters: filters(),
    favorites: fav,
    practice: (row) => start([row], "${row['topic']} · 유형 연습"),
    details: () => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProgressDetails(db: db)),
    ),
  );
  Widget settings() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      section('학습 환경'),
      SwitchListTile(
        title: const Text('다크 모드'),
        value:
            ref.watch(dark) ?? Theme.of(context).brightness == Brightness.dark,
        onChanged: (v) {
          ref.read(dark.notifier).state = v;
          db.setPref('dark', '$v');
        },
      ),
      section('데이터 관리'),
      ListTile(
        title: const Text('기기 간 동기화'),
        subtitle: const Text('개인 서버에 버전별로 저장하고 복원'),
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => SyncScreen(db: db)),
          );
          await refresh();
        },
      ),
      ListTile(
        title: const Text('전체 백업 저장'),
        subtitle: const Text('문제, 필기, 시험지, 즐겨찾기와 설정 포함'),
        onTap: () async {
          try {
            await saveBytes('study-core.scbackup', await db.backup());
          } catch (e) {
            msg(e);
          }
        },
      ),
      ListTile(
        title: const Text('백업 복원'),
        onTap: () async {
          try {
            final f = await FilePicker.platform.pickFiles(withData: true);
            if (f == null || !mounted) return;
            final ok = await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('현재 데이터를 백업 내용으로 교체할까요?'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(c, false),
                    child: const Text('취소'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('복원'),
                  ),
                ],
              ),
            );
            if (ok == true) {
              await db.restore(f.files.single.bytes!);
              await refresh();
              msg('복원했습니다.');
            }
          } catch (e) {
            msg(e);
          }
        },
      ),
      ListTile(
        title: const Text('학습 기록 CSV 저장'),
        onTap: () async {
          final r = await db.rows(
            'SELECT exam,qid,reply,mark,seconds,reason,due FROM items ORDER BY exam,pos',
          );
          await saveBytes(
            'study-history.csv',
            Uint8List.fromList(
              utf8.encode(
                '\uFEFF' +
                    const ListToCsvConverter().convert([
                      ['시험지', '문제', '답안', '채점', '초', '원인', '복습일'],
                      ...r.map((e) => e.values.toList()),
                    ]),
              ),
            ),
          );
        },
      ),
      const ListTile(
        leading: Icon(Icons.offline_bolt_outlined),
        title: Text('로컬 학습'),
        subtitle: Text('문제와 풀이 기록은 이 기기에 저장됩니다. 사용 권한이 있는 자료를 등록하세요.'),
      ),
    ],
  );
  @override
  Widget build(context) {
    final wide = MediaQuery.sizeOf(context).width >= 850;
    final body = loading
        ? const Center(child: CircularProgressIndicator())
        : loadError != null
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('문제은행을 불러오지 못했습니다.'),
                FilledButton(
                  onPressed: () {
                    setState(() => loading = true);
                    refresh();
                  },
                  child: const Text('다시 불러오기'),
                ),
                SelectableText('$loadError', maxLines: 3),
              ],
            ),
          )
        : [dashboard, bankView, learn, analytics, settings][tab]();
    return Scaffold(
      appBar: AppBar(
        title: Text(tab == 0 ? 'STUDY CORE' : names[tab]),
        backgroundColor: Theme.of(context).colorScheme.surface,
      ),
      body: SafeArea(
        child: Row(
          children: [
            if (wide)
              NavigationRail(
                selectedIndex: tab,
                labelType: NavigationRailLabelType.all,
                onDestinationSelected: (i) => setState(() => tab = i),
                destinations: [
                  for (int i = 0; i < 5; i++)
                    NavigationRailDestination(
                      icon: Icon(icons[i]),
                      label: Text(names[i]),
                    ),
                ],
              ),
            Expanded(child: body),
          ],
        ),
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (i) => setState(() => tab = i),
              destinations: [
                for (int i = 0; i < 5; i++)
                  NavigationDestination(icon: Icon(icons[i]), label: names[i]),
              ],
            ),
    );
  }
}
