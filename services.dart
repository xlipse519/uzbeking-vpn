import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_vless/flutter_vless.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:workmanager/workmanager.dart';

const vault = FlutterSecureStorage();
const _max = 2 * 1024 * 1024;
const proxyApi = String.fromEnvironment('MTPROTO_URL');

class Endpoint {
  final String name, host, config;
  final int port;
  Endpoint(this.name, this.host, this.port, this.config);
  late final String id = jsonEncode([host, port, name]);
}

List<Endpoint> parseNodes(String raw) {
  if (raw.length > _max) throw const FormatException();
  final nodes = <Endpoint>[];
  for (final entry in FlutterVless.parseMany(raw)) {
    final cfg =
        jsonDecode(entry.getFullConfiguration()) as Map<String, dynamic>;
    final remote = (cfg['outbounds'] as List)
        .where((o) => o['protocol'] == 'vless')
        .firstOrNull;
    if (remote == null) continue;
    final settings = remote['settings'];
    final target = settings['vnext']?[0] ?? settings;
    final host = target['address'] as String;
    final port = int.parse('${target['port']}');
    if (host.isEmpty || port < 1 || port > 65535) throw const FormatException();
    for (final inbound in cfg['inbounds'] ?? []) {
      inbound['listen'] = '127.0.0.1';
    }
    cfg['log'] = {'loglevel': 'none'};
    nodes.add(
      Endpoint(
        entry.remark.trim().isEmpty ? host : entry.remark,
        host,
        port,
        jsonEncode(cfg),
      ),
    );
    if (nodes.length > 512) throw const FormatException();
  }
  if (nodes.isEmpty) throw const FormatException();
  return nodes;
}

class Source {
  final String input, body, etag;
  final int expires;
  final List<Endpoint> nodes;
  Source(this.input, this.body, this.etag, this.expires, this.nodes);
  bool get online => input.startsWith('https://');
  String get label => online ? Uri.parse(input).host : nodes.first.name;
  bool get expired =>
      expires > 0 && DateTime.now().millisecondsSinceEpoch >= expires * 1000;
  Map<String, dynamic> toJson() => {
    'input': input,
    'body': online ? body : '',
    'etag': etag,
    'expires': expires,
  };
}

List<Source> decodeCache(String data) => [
  for (final m in jsonDecode(data))
    Source(
      m['input'],
      m['body'],
      m['etag'],
      m['expires'],
      parseNodes(m['body'] == '' ? m['input'] : m['body']),
    ),
];

class Pending<T> {
  final _jobs = <String, Future<T>>{};
  Future<T> run(String key, Future<T> Function() start) => _jobs.putIfAbsent(
    key,
    () => Future.sync(start).whenComplete(() {
      _jobs.remove(key);
    }),
  );
}

class Subscriptions {
  final _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 6)
    ..idleTimeout = const Duration(seconds: 18)
    ..maxConnectionsPerHost = 4;
  final _jobs = Pending<List<Source>>();
  Future<List<Source>> read() async =>
      compute(decodeCache, await vault.read(key: 'sources') ?? '[]');
  Future<({String body, HttpHeaders headers, int code})> _get(
    String url, [
    String etag = '',
  ]) async {
    final uri = Uri.parse(url);
    if (uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty)
      throw const FormatException();
    final req = await _http.getUrl(uri);
    req.followRedirects = false;
    if (etag.isNotEmpty) req.headers.set('if-none-match', etag);
    Future<({String body, HttpHeaders headers, int code})> receive() async {
      final res = await req.close();
      final data = BytesBuilder(copy: false);
      await for (final chunk in res) {
        if (data.length + chunk.length > _max) throw const FormatException();
        data.add(chunk);
      }
      if (res.statusCode != 200 && res.statusCode != 304)
        throw HttpException('HTTP ${res.statusCode}');
      return (
        body: utf8.decode(data.takeBytes()),
        headers: res.headers,
        code: res.statusCode,
      );
    }

    return receive().timeout(
      const Duration(seconds: 14),
      onTimeout: () {
        req.abort();
        throw TimeoutException('HTTP');
      },
    );
  }

  Future<Source> _load(String input, [Source? old]) async {
    var raw = input, tag = '';
    var expiry = 0;
    if (input.startsWith('https://')) {
      final r = await _get(input, old?.etag ?? '');
      if (r.code == 304) return old!;
      raw = r.body;
      tag = r.headers.value('etag') ?? '';
      expiry =
          int.tryParse(
            RegExp(r'expire\s*=\s*(\d+)')
                    .firstMatch(r.headers.value('subscription-userinfo') ?? '')
                    ?.group(1) ??
                '',
          ) ??
          0;
    }
    return Source(input, raw, tag, expiry, await compute(parseNodes, raw));
  }

  Future<List<Source>> change({String? add, String? remove}) {
    final key = jsonEncode([add, remove]);
    return _jobs.run(key, () => _commit(add, remove));
  }

  Future<List<Source>> _commit(String? add, String? remove) async {
    final dir = await getApplicationSupportDirectory();
    final lock = File('${dir.path}/subscription.lock');
    if (await lock.exists() &&
        DateTime.now().difference(await lock.lastModified()).inMinutes > 10)
      await lock.delete();
    await lock.create(exclusive: true);
    try {
      final list = await read();
      bool failed = false;
      if (remove != null) {
        list.removeWhere((s) => s.input == remove);
      } else if (add != null) {
        if (list.any((s) => s.input == add)) throw const FormatException();
        list.add(await _load(add));
      } else {
        for (int i = 0; i < list.length; i++) {
          final source = list[i];
          if (!source.online) continue;
          await lock.setLastModified(DateTime.now());
          try {
            list[i] = await _load(source.input, source);
          } catch (_) {
            failed = true;
          }
        }
      }
      final data = await compute(jsonEncode, list);
      await vault.write(key: 'sources', value: data);
      if (failed) throw const HttpException('Refresh');
      return list;
    } finally {
      await lock.delete();
    }
  }

  Future<void> proxy() async {
    final r = await _get(proxyApi);
    final secret = jsonDecode(r.body)['secret'] as String;
    if (secret.trim().isEmpty || secret.length > 1024)
      throw const FormatException();
    final url = Uri.https('t.me', '/proxy', {
      'server': 'subuzbeking.duckdns.org',
      'port': '2443',
      'secret': secret,
    });
    if (!await launchUrl(url, mode: LaunchMode.externalApplication))
      throw const HttpException('Telegram');
  }

  void dispose() => _http.close(force: true);
}

@pragma('vm:entry-point')
void worker() {
  Workmanager().executeTask((task, data) async {
    final api = Subscriptions();
    try {
      await api.change();
      return true;
    } catch (_) {
      return false;
    } finally {
      api.dispose();
    }
  });
}

Future<void> schedule(bool enabled) async {
  if (!enabled) {
    await Workmanager().cancelByUniqueName('subscriptions');
    return;
  }
  await Workmanager().registerPeriodicTask(
    'subscriptions',
    'subscriptions',
    frequency: const Duration(hours: 6),
    initialDelay: const Duration(hours: 6),
    constraints: Constraints(networkType: NetworkType.connected),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
  );
}

class Pings {
  int _epoch = 0;
  final _active = <ConnectionTask<Socket>>{};
  void cancel() {
    _epoch++;
    for (final task in _active) {
      task.cancel();
    }
    _active.clear();
  }

  Future<void> run(
    List<Endpoint> nodes,
    void Function(String, int) result,
  ) async {
    cancel();
    final id = _epoch;
    var index = 0;
    Future<void> probe() async {
      while (id == _epoch && index < nodes.length) {
        final n = nodes[index++];
        final watch = Stopwatch()..start();
        ConnectionTask<Socket>? task;
        try {
          task = await Socket.startConnect(n.host, n.port);
          if (id != _epoch) {
            task.cancel();
            (await task.socket).destroy();
            return;
          }
          _active.add(task);
          final socket = await task.socket.timeout(const Duration(seconds: 4));
          socket.destroy();
          if (id == _epoch) result(n.id, watch.elapsedMilliseconds);
        } catch (_) {
          task?.cancel();
          if (id == _epoch) result(n.id, -1);
        } finally {
          _active.remove(task);
        }
      }
    }

    await Future.wait(List.generate(4, (_) => probe()));
  }
}

class Tunnel {
  final FlutterVless core;
  Tunnel(void Function(VlessStatus) onStatus)
    : core = FlutterVless(onStatusChanged: onStatus);
  Future<void> init() => core.initializeVless(
    notificationIconResourceName: 'ic_launcher',
    notificationIconResourceType: 'mipmap',
  );
  Future<void> start(Endpoint endpoint, List<String> bypass) async {
    if (!await core.requestPermission())
      throw const HttpException('Permission');
    await core.startVless(
      remark: 'UzbekingVPN',
      config: endpoint.config,
      blockedApps: bypass,
      proxyOnly: false,
    );
  }

  Future<void> stop() => core.stopVless();
}
