import 'dart:io';
import 'dart:ui' as ui;

import 'package:ewumate/core/data/data_providers.dart';
import 'package:ewumate/core/data/sync/sync_status.dart';
import 'package:ewumate/core/theme/app_theme.dart';
import 'package:ewumate/core/theme/ewu_theme_extension.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// Where [capture] saves pictures of the screens; nothing is saved when unset.
final _dumpDir = Platform.environment['DUMP_PREVIEWS_DIR'];

class _IdleSync extends SyncStatusNotifier {
  @override
  SyncStatus build() => const SyncStatus();
}

/// Draws [child] as a phone screen with the app's own theme.
Future<void> pumpPhone(
  WidgetTester tester,
  Widget child, {
  bool dark = false,
  Size size = const Size(390, 844),
  double textScale = 1.0,
  List<dynamic> overrides = const [],
  bool settle = true,
}) async {
  await tester.runAsync(_loadIcons);
  EwuColors.current = dark ? EwuColors.dark : EwuColors.light;
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = size * 2.0;
  addTearDown(tester.view.reset);
  final router = GoRouter(routes: [GoRoute(path: '/', builder: (_, __) => child)]);
  addTearDown(router.dispose);
  await tester.pumpWidget(ProviderScope(
    overrides: [syncStatusProvider.overrideWith(_IdleSync.new), ...overrides.cast()],
    child: MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      routerConfig: router,
      builder: (context, widget) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: true),
        child: RepaintBoundary(key: const Key('capture_root'), child: widget!),
      ),
    ),
  ));
  await tester.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e, onError: (_, __) {});
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  });
  settle ? await tester.pumpAndSettle() : await tester.pump(const Duration(milliseconds: 400));
}

/// Icons are squares in tests; pictures get the real ones when Flutter's own copy is found.
Future<void> _loadIcons() async {
  if (_dumpDir == null || _iconsLoaded) return;
  _iconsLoaded = true;
  final file = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (!file.existsSync()) return;
  final bytes = file.readAsBytesSync();
  await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(bytes)))).load();
}

bool _iconsLoaded = false;

Future<void> capture(WidgetTester tester, String name) async {
  if (_dumpDir == null || _dumpDir!.isEmpty) return;
  final image = tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('capture_root'))).toImageSync(pixelRatio: 2);
  await tester.runAsync(() async {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await (await File('$_dumpDir/$name.png').create(recursive: true)).writeAsBytes(bytes!.buffer.asUint8List());
  });
  image.dispose();
}

/// Draws a screen in light, in dark, and on a small phone with large text; none
/// may overflow. [then] can tap or check something first.
void screens(
  String name,
  Widget Function() build, {
  List<dynamic> overrides = const [],
  Future<void> Function(WidgetTester)? then,
}) {
  for (final (label, dark, size, scale) in [
    ('light', false, const Size(390, 844), 1.0),
    ('dark', true, const Size(390, 844), 1.0),
    ('small', false, const Size(340, 640), 1.35),
  ]) {
    testWidgets('$name, $label', (tester) async {
      await pumpPhone(tester, build(), dark: dark, size: size, textScale: scale, overrides: overrides);
      if (then != null) await then(tester);
      expect(tester.takeException(), isNull);
      await capture(tester, '${name}_$label');
    });
  }
}
