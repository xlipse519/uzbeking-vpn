import 'dart:ui' show Size;

import 'package:uzbekingvpn/main.dart';
import 'package:uzbekingvpn/controller.dart';

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:uzbekingvpn/services.dart';

const link =
    'vless://12345678-1234-4234-8234-123456789abc@example.com:443?type=tcp&security=tls&sni=example.com#Demo';
void main() {
  test('Deduplicate requests and release after completion or error', () async {
    final requests = Pending<int>();
    int calls = 0;
    Future<int> fetch() async => ++calls;
    final a = requests.run('A', fetch), b = requests.run('A', fetch);
    expect(identical(a, b), true);
    expect(await a, 1);
    await expectLater(
      requests.run('A', () async => throw const FormatException()),
      throwsFormatException,
    );
    expect(await requests.run('A', fetch), 2);
  });
  test('VLESS Reality transport', () {
    final s = link.replaceFirst(
      'security=tls',
      'security=reality&fp=chrome&pbk=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA&sid=abcd',
    );
    final config = jsonDecode(parseNodes(s).single.config);
    final out = (config['outbounds'] as List).firstWhere(
      (o) => o['protocol'] == 'vless',
    );
    expect(out['streamSettings']['security'], 'reality');
    expect(
      out['streamSettings']['realitySettings']['serverName'],
      'example.com',
    );
  });
  test('VLESS & Base64', () {
    final raw = base64Encode(utf8.encode('$link\n$link'));
    expect(parseNodes(raw).length, 2);
    final n = parseNodes(link).single;
    expect(n.host, 'example.com');
    expect(n.port, 443);
    expect(n.name, 'Demo');
  });
  test('JSON list', () {
    final n = parseNodes(link).single;
    expect(parseNodes('[${n.config}]').single.host, 'example.com');
  });
  test('Encrypted cache payload round trip', () {
    final source = Source(
      'https://example.com/sub',
      link,
      'v1',
      123,
      parseNodes(link),
    );
    final s = decodeCache(jsonEncode([source])).single;
    expect(s.nodes.single.port, 443);
    expect(s.etag, 'v1');
    expect(s.expired, true);
  });
  test('Reject malformed inputs', () {
    expect(() => parseNodes('invalid'), throwsA(anything));
  });
  testWidgets('Dashboard and tabs', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = Controller();
    await tester.pumpWidget(Client(c));
    expect(find.text('Отключено'), findsOneWidget);
    for (final tab in ['Серверы', 'Логи', 'Настройки', 'Главная']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    c.api.dispose();
  });
}
