import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_vless/flutter_vless.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:workmanager/workmanager.dart';

import 'services.dart';

class Controller extends ChangeNotifier with WidgetsBindingObserver {
  final api = Subscriptions(), probes = Pings();
  final traffic = ValueNotifier(VlessStatus());
  final pings = ValueNotifier(<String, int>{});
  late final tunnel = Tunnel(onStatus);
  final logs = <String>[];
  List<Source> sources = [];
  List<Endpoint> nodes = [];
  List<String> bypass = [];
  String? draft;
  String choice = '', picture = '';
  int page = 0;
  bool en = false,
      auto = false,
      refresh = true,
      visible = true,
      busy = false,
      ready = false,
      starting = false,
      checking = false,
      onlyErrors = false;
  double shade = .25, blur = 0;
  VlessConnectionState state = VlessConnectionState.disconnected;
  bool get offline => state == VlessConnectionState.disconnected && !starting;
  bool get connected => state == VlessConnectionState.connected;
  Endpoint? get current =>
      nodes.where((n) => n.id == choice).firstOrNull ?? nodes.firstOrNull;
  Source? get source =>
      sources.where((s) => s.nodes.contains(current)).firstOrNull;
  String t(String ru, String english) => en ? english : ru;
  final messenger = GlobalKey<ScaffoldMessengerState>();
  void log(String message, {bool error = false}) {
    logs.insert(
      0,
      '${DateTime.now().toIso8601String().substring(11, 19)}  ${error ? 'ERROR' : 'INFO'}  $message',
    );
    if (logs.length > 300) logs.removeLast();
    if (error)
      messenger.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    notifyListeners();
  }

  Future<void> init() async {
    WidgetsBinding.instance.addObserver(this);
    try {
      final cfg = jsonDecode(await vault.read(key: 'options') ?? '{}');
      en = cfg['en'] == true;
      auto = cfg['auto'] == true;
      refresh = cfg['refresh'] != false;
      choice = cfg['id'] ?? '';
      bypass = List<String>.from(cfg['bypass'] ?? []);
      shade = cfg['shade'] ?? .25;
      blur = cfg['blur'] ?? 0.0;
      picture = cfg['picture'] ?? '';
      if (!File(picture).existsSync()) picture = '';
      load(await api.read());
    } catch (_) {
      log(t('Ошибка чтения кэша', 'Cannot read cache'), error: true);
    }
    try {
      await tunnel.init();
      ready = true;
      log('UzbekingVPN · Xray');
      if (auto && current != null && offline) await toggle();
    } catch (_) {
      log(
        t('Ошибка инициализации VPN', 'VPN initialization failed'),
        error: true,
      );
    }
    try {
      await Workmanager().initialize(worker);
      await schedule(refresh && sources.any((s) => s.online));
    } catch (_) {
      log(t('Ошибка планировщика', 'Scheduler error'), error: true);
    }
  }

  void load(List<Source> data) {
    sources = data;
    nodes = data.expand((s) => s.nodes).toList();
    notifyListeners();
    if (visible && nodes.isNotEmpty) ping(all: page == 1);
  }

  Future<void> save() async {
    notifyListeners();
    try {
      await vault.write(
        key: 'options',
        value: jsonEncode({
          'en': en,
          'auto': auto,
          'refresh': refresh,
          'id': choice,
          'bypass': bypass,
          'shade': shade,
          'blur': blur,
          'picture': picture,
        }),
      );
    } catch (_) {
      log(t('Настройки не сохранены', 'Preferences not saved'), error: true);
    }
  }

  void repaint() => notifyListeners();
  void navigate(int index) {
    page = index;
    notifyListeners();
    if (index == 1)
      ping();
    else if (index != 0)
      cancel();
  }

  void cancel() {
    probes.cancel();
    checking = false;
  }

  int generation = 0;
  Future<void> ping({bool all = true}) async {
    if (current == null) return;
    final id = ++generation;
    checking = true;
    notifyListeners();
    final results = <String, int>{};
    await probes.run(all ? nodes : [current!], (k, v) {
      results[k] = v;
    });
    if (id == generation && checking) {
      pings.value = results;
      checking = false;
      notifyListeners();
    }
  }

  Future<bool> change({String? add, String? remove}) async {
    if (busy || !offline) return false;
    busy = true;
    cancel();
    notifyListeners();
    try {
      final data = await api.change(add: add, remove: remove);
      if (add != null) choice = data.last.nodes.first.id;
      load(data);
      choice = current?.id ?? '';
      await save();
      await schedule(refresh && sources.any((s) => s.online));
      log(t('Список обновлён', 'List updated'));
      return true;
    } catch (e) {
      log(
        e is HttpException
            ? t(
                'Ошибка HTTP. Проверьте подписку',
                'HTTP error. Check subscription',
              )
            : t(
                'Проверьте источник, формат и сеть',
                'Check source, format and network',
              ),
        error: true,
      );
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  void onStatus(VlessStatus status) {
    if (visible) traffic.value = status;
    if (status.connectionState != state) {
      state = status.connectionState;
      log('VPN · ${state.name}');
    }
  }

  Future<void> toggle() async {
    if (!ready || starting || busy) return;
    final node = current;
    if (offline && (node == null || source!.expired)) {
      navigate(1);
      return;
    }
    final stop = !offline;
    starting = true;
    notifyListeners();
    try {
      if (stop) {
        await tunnel.stop();
      } else {
        await tunnel.start(node!, bypass);
      }
    } catch (_) {
      log(
        t(
          'Не удалось изменить состояние VPN. Проверьте разрешение и профиль',
          'VPN action failed. Check permission and profile',
        ),
        error: true,
      );
    } finally {
      starting = false;
      notifyListeners();
    }
  }

  Future<void> proxy() async {
    if (proxyApi.isEmpty) {
      log(t('Не задан MTPROTO_URL', 'MTPROTO_URL is missing'), error: true);
      return;
    }
    try {
      await api.proxy();
    } catch (_) {
      log(t('Прокси недоступен', 'Proxy unavailable'), error: true);
    }
  }

  Future<void> photo() async {
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1920,
        maxHeight: 2400,
        imageQuality: 90,
      );
      if (image == null) return;
      final dir = await getApplicationSupportDirectory();
      final old = picture;
      picture = (await File(
        image.path,
      ).copy('${dir.path}/${DateTime.now().millisecondsSinceEpoch}.jpg')).path;
      await save();
      if (old.isNotEmpty) await File(old).delete();
    } catch (_) {
      log(t('Ошибка фотографии', 'Image error'), error: true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState value) {
    visible = value == AppLifecycleState.resumed;
    notifyListeners();
    if (!visible) {
      cancel();
      return;
    }
    if (!busy && offline)
      api
          .read()
          .then((data) {
            if (!busy && offline) load(data);
          })
          .catchError((Object _) {
            log(t('Ошибка кэша', 'Cache error'), error: true);
          });
  }
}
