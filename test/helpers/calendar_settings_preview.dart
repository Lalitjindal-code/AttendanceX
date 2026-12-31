import 'dart:ui' as ui;
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:attendify/core/theme/app_theme.dart';

Future<void> checkView(WidgetTester tester, String title, Widget widget) async {
  const export = bool.fromEnvironment('EXPORT_CALENDAR');
  if (export) {
    for (final font in ['PlusJakartaSans', 'Inter', 'MaterialIcons']) {
      final loader = FontLoader(font)
        ..addFont(
          rootBundle.load(
            font == 'MaterialIcons'
                ? 'fonts/MaterialIcons-Regular.otf'
                : 'assets/fonts/$font.ttf',
          ),
        );
      await tester.runAsync(loader.load);
    }
  }
  addTearDown(() => tester.binding.setSurfaceSize(null));
  for (final small in [false, true]) {
    final key = GlobalKey();
    await tester.binding.setSurfaceSize(
      small ? const Size(320, 1500) : const Size(390, 905),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: (title == 'Settings') != small
            ? AppTheme.amoled
            : AppTheme.light,
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: small,
              textScaler: TextScaler.linear(small ? 1.5 : 1),
            ),
            child: RepaintBoundary(key: key, child: widget),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(Scaffold), findsWidgets);
    if (export && !small) {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1.25);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          'build/$title.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }
  }
}
