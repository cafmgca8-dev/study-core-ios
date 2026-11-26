import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'store.dart';

class SyncScreen extends StatefulWidget {
  final Store db;
  const SyncScreen({super.key, required this.db});
  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  final host = TextEditingController(), token = TextEditingController();
  List<String> versions = [];
  bool busy = false;
  String status = '';
  @override
  void dispose() {
    host.dispose();
    token.dispose();
    super.dispose();
  }

  Future<Uint8List> request(
    String method,
    String path, [
    Uint8List? bytes,
  ]) async {
    final url = Uri.parse(host.text.trim());
    if (url.scheme != 'https' ||
        url.host == '' ||
        url.userInfo.isNotEmpty ||
        token.text.isEmpty)
      throw const FormatException('HTTPS 서버 주소와 접근 토큰이 필요합니다.');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.openUrl(method, url.resolve(path));
      req.followRedirects = false;
      req.headers.set('Authorization', 'Bearer ${token.text}');
      if (bytes != null) {
        req.contentLength = bytes.length;
        req.add(bytes);
      }
      final res = await req.close().timeout(const Duration(seconds: 120));
      if (res.statusCode < 200 || res.statusCode >= 300)
        throw HttpException('서버 응답 ${res.statusCode}');
      final data = BytesBuilder(copy: false);
      await for (final part in res) {
        data.add(part);
      }
      return data.takeBytes();
    } finally {
      client.close(force: true);
    }
  }

  Future<void> action(Future<void> Function() task) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await task();
      versions = List<String>.from(
        jsonDecode(utf8.decode(await request('GET', '/snapshots'))),
      );
      status = '동기화 기록을 갱신했습니다.';
    } catch (e) {
      status = '$e';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> confirm(String s) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(s),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('확인'),
            ),
          ],
        ),
      ) ??
      false;
  @override
  Widget build(context) => Scaffold(
    appBar: AppBar(title: const Text('기기 간 동기화')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          '개인 서버에 문제은행과 필기 전체를 버전별로 보관합니다. 다른 기기에서 같은 서버에 연결해 버전을 선택하세요.',
        ),
        TextField(
          controller: host,
          decoration: const InputDecoration(labelText: '개인 서버 HTTPS 주소'),
        ),
        TextField(
          controller: token,
          obscureText: true,
          decoration: const InputDecoration(labelText: '개인 서버 접근 토큰'),
        ),
        Wrap(
          children: [
            TextButton(
              onPressed: busy ? null : () => action(() async {}),
              child: const Text('버전 목록'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (await confirm('문제와 필기, 기록을 이 서버에 업로드할까요?'))
                        await action(() async {
                          await request(
                            'POST',
                            '/snapshots',
                            await widget.db.backup(),
                          );
                        });
                    },
              child: const Text('현재 버전 업로드'),
            ),
          ],
        ),
        if (busy) const LinearProgressIndicator(),
        Text(status),
        for (final v in versions)
          ListTile(
            title: Text(v.split('-').first),
            subtitle: Text(v.split('-').last, maxLines: 1),
            onTap: busy
                ? null
                : () async {
                    if (await confirm('현재 상태도 서버에 보존하고 선택한 버전으로 복원할까요?'))
                      await action(() async {
                        final next = await request('GET', '/snapshots/$v');
                        await request(
                          'POST',
                          '/snapshots',
                          await widget.db.backup(),
                        );
                        await widget.db.restore(next);
                      });
                  },
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: busy
                  ? null
                  : () async {
                      if (await confirm('선택한 서버 버전을 삭제할까요?'))
                        await action(() async {
                          await request('DELETE', '/snapshots/$v');
                        });
                    },
            ),
          ),
      ],
    ),
  );
}
