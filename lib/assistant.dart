import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'store.dart';

String _sessionToken = '';
Future<String?> askModel(
  BuildContext context,
  Store db,
  String op,
  String body,
  String reply, {
  String image = '',
}) async {
  final endpoint = TextEditingController(text: await db.pref('gateway'));
  final token = TextEditingController(text: _sessionToken);
  if (!context.mounted) return null;
  final consent = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('외부 AI 사용'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '이 문항의 본문${reply.isEmpty ? '' : '과 제출 답안'}${image.isEmpty ? '' : ' 및 필기 이미지'}를 아래 서버와 연결된 AI 제공자에게 전송합니다. 결과는 검토용입니다.',
            ),
            TextField(
              controller: endpoint,
              decoration: const InputDecoration(labelText: '개인 AI 서버 HTTPS 주소'),
            ),
            TextField(
              controller: token,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: '접근 토큰 (현재 실행 동안만 유지)',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, true),
          child: const Text('동의하고 전송'),
        ),
      ],
    ),
  );
  final address = endpoint.text.trim(), secret = token.text.trim();
  if (consent != true) return null;
  final url = Uri.parse(address);
  if (url.scheme != 'https' ||
      url.host.isEmpty ||
      url.userInfo.isNotEmpty ||
      secret.isEmpty)
    throw const FormatException('HTTPS 서버와 접근 토큰을 확인하세요.');
  await db.setPref('gateway', address);
  _sessionToken = secret;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
  try {
    final req = await client.postUrl(url.resolve('/task'));
    req.followRedirects = false;
    req.headers.contentType = ContentType.json;
    req.headers.set('Authorization', 'Bearer $secret');
    req.add(
      utf8.encode(
        jsonEncode({
          'operation': op,
          'body': body,
          'reply': reply,
          'image': image,
        }),
      ),
    );
    final res = await req.close().timeout(const Duration(seconds: 90));
    if (res.statusCode != 200)
      throw HttpException('AI 서버 응답 ${res.statusCode}');
    return jsonDecode(await utf8.decoder.bind(res).join())['text'] as String;
  } finally {
    client.close(force: true);
  }
}
