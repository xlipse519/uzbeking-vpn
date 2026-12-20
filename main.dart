import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'controller.dart';
import 'services.dart';

const muted = Color(0xffa1a1a1),
    edge = Color(0x1fffffff),
    surface = Color(0xff111111);
const digits = TextStyle(fontFeatures: [ui.FontFeature.tabularFigures()]);
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final c = Controller();
  runApp(Client(c));
  c.init();
}

class Client extends StatelessWidget {
  final Controller c;
  const Client(this.c, {super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'UzbekingVPN',
    debugShowCheckedModeBanner: false,
    scaffoldMessengerKey: c.messenger,
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xff090909),
      colorScheme: const ColorScheme.dark(
        primary: Colors.white,
        onPrimary: Colors.black,
        surface: surface,
        onSurface: Colors.white,
        secondary: Colors.white,
      ),
      dividerColor: edge,
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xff090909),
        surfaceTintColor: Colors.transparent,
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: edge,
        height: 66,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        showDragHandle: true,
      ),
    ),
    home: Dashboard(c),
  );
}

class Dashboard extends StatelessWidget {
  final Controller c;
  const Dashboard(this.c, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final t = c.t;
      return Scaffold(
        appBar: AppBar(
          title: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                Icon(Icons.shield_outlined),
                SizedBox(width: 7),
                Text(
                  'UzbekingVPN',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          actions: [
            FilledButton.icon(
              onPressed: c.proxy,
              icon: const Icon(Icons.send_rounded, size: 16),
              label: Text(t('Наш прокси', 'Our proxy')),
            ),
            const SizedBox(width: 12),
          ],
        ),
        body: SafeArea(
          child: TickerMode(
            enabled: c.visible,
            child: switch (c.page) {
              0 => home(context),
              1 => servers(context),
              2 => logs(context),
              _ => settings(context),
            },
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: c.page,
          onDestinationSelected: c.navigate,
          destinations: [
            for (final item in [
              (Icons.home_outlined, t('Главная', 'Home')),
              (Icons.dns_outlined, t('Серверы', 'Servers')),
              (Icons.article_outlined, t('Логи', 'Logs')),
              (Icons.settings_outlined, t('Настройки', 'Settings')),
            ])
              NavigationDestination(icon: Icon(item.$1), label: item.$2),
          ],
        ),
      );
    },
  );
  Widget box(Widget child) => Container(
    margin: const EdgeInsets.only(top: 10),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: surface,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: edge),
    ),
    child: Material(type: MaterialType.transparency, child: child),
  );
  Widget row(IconData icon, String label, String title, VoidCallback? tap) =>
      box(
        ListTile(
          onTap: tap,
          leading: Icon(icon),
          title: Text(
            label,
            style: const TextStyle(color: muted, fontSize: 13),
          ),
          subtitle: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          trailing: const Icon(Icons.chevron_right, color: muted),
        ),
      );
  String status(Source? s) {
    if (s == null) return c.t('Добавить', 'Add');
    if (s.expired) return c.t('Истекла', 'Expired');
    if (!s.online) return c.t('Локальный профиль', 'Local profile');
    if (s.expires == 0) return c.t('Загружена', 'Loaded');
    return '${c.t('До', 'Until')} ${DateTime.fromMillisecondsSinceEpoch(s.expires * 1000).toLocal().toString().split(' ').first}';
  }

  Widget home(BuildContext context) {
    final t = c.t;
    final label = c.connected
        ? t('Подключено', 'Connected')
        : c.offline
        ? t('Отключено', 'Disconnected')
        : t('Подключение…', 'Connecting…');
    return LayoutBuilder(
      builder: (context, size) => ListView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        children: [
          box(
            SizedBox(
              height: (size.maxHeight - 203).clamp(412.0, 760.0),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: ImageFiltered(
                      imageFilter: ui.ImageFilter.blur(
                        sigmaX: c.blur,
                        sigmaY: c.blur,
                      ),
                      enabled: c.blur > 0,
                      child: c.picture.isEmpty
                          ? Image.asset('assets/alpine.jpg', fit: BoxFit.fill)
                          : Image.file(
                              File(c.picture),
                              fit: BoxFit.cover,
                              cacheWidth: 1080,
                            ),
                    ),
                  ),
                  ColoredBox(color: Colors.black.withValues(alpha: c.shade)),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.center,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Colors.black87],
                      ),
                    ),
                  ),
                  Column(
                    children: [
                      const Padding(
                        padding: EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Icon(Icons.verified_user_outlined, size: 16),
                            SizedBox(width: 6),
                            Text(
                              'VLESS · Reality',
                              style: TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      RepaintBoundary(
                        child: PowerButton(
                          connected: c.connected,
                          pending: !c.offline && !c.connected,
                          onTap: !c.ready || c.starting
                              ? null
                              : c.current == null
                              ? () => add(context)
                              : c.toggle,
                          label: label,
                        ),
                      ),
                      Text(
                        label,
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ValueListenableBuilder(
                        valueListenable: c.traffic,
                        builder: (_, s, child) => Text(
                          Duration(seconds: c.connected ? s.duration : 0)
                              .toString()
                              .split('.')
                              .first
                              .padLeft(8, '0'),
                          style: digits.copyWith(
                            color: muted,
                            letterSpacing: 2,
                          ),
                        ),
                      ),
                      const Spacer(),
                      ValueListenableBuilder(
                        valueListenable: c.traffic,
                        builder: (_, s, child) => Row(
                          children: [
                            metric(
                              Icons.signal_cellular_alt,
                              t('Пинг', 'Ping'),
                              latency(c.current),
                            ),
                            metric(
                              Icons.arrow_downward,
                              t('Загрузка', 'Download'),
                              bytes(s.download),
                            ),
                            metric(
                              Icons.arrow_upward,
                              t('Отдача', 'Upload'),
                              bytes(s.upload),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 25),
                    ],
                  ),
                ],
              ),
            ),
          ),
          row(
            Icons.language,
            t('Текущий сервер', 'Current server'),
            c.current?.name ?? t('Добавить сервер', 'Add server'),
            !c.offline
                ? null
                : () => c.nodes.isEmpty ? add(context) : choose(context),
          ),
          row(
            Icons.layers_outlined,
            t('Подписка', 'Subscription'),
            status(c.source),
            () => c.navigate(1),
          ),
        ],
      ),
    );
  }

  String bytes(int value) =>
      '${(value / 1048576).toStringAsFixed(2)} ${c.t('МБ', 'MB')}';
  String latency(Endpoint? n) {
    final v = c.pings.value[n?.id];
    return v == null
        ? '—'
        : v < 0
        ? '×'
        : '$v ${c.t('мс', 'ms')}';
  }

  Widget metric(IconData icon, String title, String value) => Expanded(
    child: Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16),
              const SizedBox(width: 3),
              Text(title, style: const TextStyle(color: muted, fontSize: 12)),
            ],
          ),
        ),
        const SizedBox(height: 6),
        FittedBox(child: Text(value, style: digits.copyWith(fontSize: 17))),
      ],
    ),
  );
  Widget node(BuildContext context, Endpoint n) => ListTile(
    leading: Icon(c.current == n ? Icons.check_circle : Icons.public),
    title: Text(n.name, maxLines: 1, overflow: TextOverflow.ellipsis),
    trailing: Text(latency(n), style: digits),
    onTap: !c.offline || c.busy
        ? null
        : () {
            c.choice = n.id;
            c.save();
            if (Navigator.canPop(context)) Navigator.pop(context);
            c.navigate(0);
            c.ping(all: false);
          },
  );
  Future<void> choose(BuildContext context) async {
    c.ping();
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => ListenableBuilder(
        listenable: c,
        builder: (_, child) => SafeArea(
          child: ListView.builder(
            itemCount: c.nodes.length,
            itemBuilder: (_, i) => node(ctx, c.nodes[i]),
          ),
        ),
      ),
    );
    c.cancel();
  }

  Future<void> add(BuildContext context) async {
    final controller = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(c.t('Новая подписка', 'New subscription')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(c.t('Только доверенные источники', 'Trusted sources only')),
              TextField(
                controller: controller,
                autocorrect: false,
                enableSuggestions: false,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: 'https:// · vless:// · JSON · Base64',
                ),
              ),
              TextButton.icon(
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('QR'),
                onPressed: () async {
                  final code = await Navigator.push<String>(
                    ctx,
                    MaterialPageRoute(builder: (_) => const Scanner()),
                  );
                  if (code != null && ctx.mounted) controller.text = code;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(c.t('Отмена', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(c.t('Добавить', 'Add')),
          ),
        ],
      ),
    );
    if (raw != null && raw.isNotEmpty && await c.change(add: raw))
      c.navigate(0);
  }

  Widget servers(BuildContext context) {
    final t = c.t;
    final enabled = c.offline && !c.busy;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Row(
                  children: [
                    FilledButton.icon(
                      onPressed: enabled ? () => add(context) : null,
                      icon: const Icon(Icons.add),
                      label: Text(t('Добавить', 'Add')),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: t('Обновить', 'Refresh'),
                      onPressed: enabled ? () => c.change() : null,
                      icon: const Icon(Icons.refresh),
                    ),
                    IconButton(
                      tooltip: 'TCP',
                      onPressed: c.checking
                          ? () {
                              c.cancel();
                              c.repaint();
                            }
                          : () => c.ping(),
                      icon: Icon(c.checking ? Icons.close : Icons.network_ping),
                    ),
                  ],
                ),
                if (c.busy || c.checking) const LinearProgressIndicator(),
                if (!c.offline)
                  Text(
                    t(
                      'Отключите VPN для изменения списка',
                      'Disconnect VPN to edit servers',
                    ),
                  ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t('Обновлять каждые 6 ч', 'Refresh every 6 h')),
                  value: c.refresh,
                  onChanged: (v) async {
                    try {
                      await schedule(v && c.sources.any((s) => s.online));
                      c.refresh = v;
                      await c.save();
                    } catch (_) {
                      c.log(
                        t('Ошибка расписания', 'Scheduling failed'),
                        error: true,
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        SliverList.builder(
          itemCount: c.sources.length,
          itemBuilder: (_, i) {
            final s = c.sources[i];
            return ListTile(
              leading: const Icon(Icons.layers_outlined),
              title: Text(
                s.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(status(s)),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: enabled ? () => c.change(remove: s.input) : null,
              ),
            );
          },
        ),
        SliverToBoxAdapter(
          child: ListTile(
            title: Text('${t('Серверы', 'Servers')} · ${c.nodes.length}'),
          ),
        ),
        SliverList.builder(
          itemCount: c.nodes.length,
          itemBuilder: (_, i) => node(context, c.nodes[i]),
        ),
      ],
    );
  }

  Widget logs(BuildContext context) {
    final lines = c.logs
        .where((l) => !c.onlyErrors || l.contains('ERROR'))
        .toList();
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: CheckboxListTile(
                value: c.onlyErrors,
                onChanged: (v) {
                  c.onlyErrors = v!;
                  c.repaint();
                },
                title: Text(c.t('Только ошибки', 'Errors only')),
              ),
            ),
            IconButton(
              onPressed: () =>
                  Clipboard.setData(ClipboardData(text: lines.join('\n'))),
              icon: const Icon(Icons.copy),
            ),
            IconButton(
              onPressed: () {
                c.logs.clear();
                c.repaint();
              },
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
        Expanded(
          child: ListView.builder(
            itemCount: lines.length,
            itemBuilder: (_, i) =>
                ListTile(dense: true, title: Text(lines[i], style: digits)),
          ),
        ),
      ],
    );
  }

  Widget settings(BuildContext context) {
    final t = c.t;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        ListTile(
          title: Text(t('Язык', 'Language')),
          trailing: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('RU')),
              ButtonSegment(value: true, label: Text('EN')),
            ],
            selected: {c.en},
            onSelectionChanged: (v) {
              c.en = v.first;
              c.save();
            },
          ),
        ),
        SwitchListTile(
          title: Text(t('Подключаться при запуске', 'Connect at startup')),
          value: c.auto,
          onChanged: (v) {
            c.auto = v;
            c.save();
          },
        ),
        ListTile(
          leading: const Icon(Icons.photo_outlined),
          title: Text(t('Фон из галереи', 'Gallery background')),
          onTap: c.photo,
          trailing: c.picture.isEmpty
              ? null
              : IconButton(
                  onPressed: () {
                    final old = c.picture;
                    c.picture = '';
                    c.save();
                    File(old).delete().ignore();
                  },
                  icon: const Icon(Icons.clear),
                ),
        ),
        Text(t('Затемнение', 'Dimming')),
        Slider(
          value: c.shade,
          onChanged: (v) {
            c.shade = v;
            c.repaint();
          },
          onChangeEnd: (_) => c.save(),
        ),
        Text(t('Размытие', 'Blur')),
        Slider(
          max: 25,
          value: c.blur,
          onChanged: (v) {
            c.blur = v;
            c.repaint();
          },
          onChangeEnd: (_) => c.save(),
        ),
        TextFormField(
          initialValue: c.draft ?? c.bypass.join(', '),
          maxLines: 3,
          decoration: InputDecoration(
            labelText: t('Приложения вне VPN', 'Apps outside VPN'),
            helperText: t(
              'Имена пакетов через запятую · после перезапуска VPN',
              'Package IDs separated by commas · reconnect VPN',
            ),
            helperMaxLines: 2,
          ),
          onFieldSubmitted: (s) => saveApps(s),
          onChanged: (s) => c.draft = s,
        ),
        FilledButton(
          onPressed: () => saveApps(c.draft ?? c.bypass.join(',')),
          child: Text(t('Сохранить исключения', 'Save exclusions')),
        ),
      ],
    );
  }

  void saveApps(String text) {
    final list = text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();
    if (list.any(
      (s) => !RegExp(r'^[a-zA-Z][\w]*(\.[a-zA-Z][\w]*)+$').hasMatch(s),
    )) {
      c.log(c.t('Некорректное имя пакета', 'Invalid package ID'), error: true);
      return;
    }
    c.bypass = list;
    c.draft = null;
    c.save();
    c.navigate(0);
  }
}

class Scanner extends StatefulWidget {
  const Scanner({super.key});
  @override
  State<Scanner> createState() => _ScannerState();
}

class _ScannerState extends State<Scanner> {
  bool done = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('QR')),
    body: MobileScanner(
      onDetect: (capture) {
        final value = capture.barcodes.firstOrNull?.rawValue;
        if (value != null && !done) {
          done = true;
          Navigator.pop(context, value);
        }
      },
    ),
  );
}

class PowerButton extends StatefulWidget {
  final bool pending, connected;
  final VoidCallback? onTap;
  final String label;
  const PowerButton({
    super.key,
    required this.pending,
    required this.connected,
    required this.onTap,
    required this.label,
  });
  @override
  State<PowerButton> createState() => _PowerState();
}

class _PowerState extends State<PowerButton>
    with SingleTickerProviderStateMixin {
  late final animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1350),
  );
  void sync() {
    if (widget.connected) {
      animation.repeat(reverse: true);
    } else {
      animation.reset();
    }
  }

  @override
  void initState() {
    super.initState();
    sync();
  }

  @override
  void didUpdateWidget(PowerButton old) {
    super.didUpdateWidget(old);
    if (old.connected != widget.connected) sync();
  }

  @override
  void dispose() {
    animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 221,
    child: Stack(
      alignment: Alignment.center,
      children: [
        for (final d in [204.0, 180.0, 156.0])
          ScaleTransition(
            scale: Tween(begin: 1.0, end: 1.06).animate(animation),
            child: Container(
              width: d,
              height: d,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: edge),
              ),
            ),
          ),
        if (widget.pending)
          const SizedBox.square(
            dimension: 150,
            child: CircularProgressIndicator(color: Colors.white),
          ),
        Container(
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: Colors.white30, blurRadius: 38)],
          ),
          child: IconButton.filled(
            tooltip: widget.label,
            onPressed: widget.onTap,
            style: IconButton.styleFrom(
              fixedSize: const Size.square(132),
              backgroundColor: widget.connected ? surface : Colors.white,
              foregroundColor: widget.connected ? Colors.white : Colors.black,
            ),
            icon: const Icon(Icons.power_settings_new, size: 62),
          ),
        ),
      ],
    ),
  );
}
