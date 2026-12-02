import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setmefit/pages/health_activity_page.dart';

void main() {
  final now = DateTime.now();
  final int daysInMonth = DateTime(now.year, now.month + 1, 0).day;

  List<Map<String, dynamic>?> buildSampleMonthData() {
    final list = List<Map<String, dynamic>?>.filled(daysInMonth, null);
    list[now.day - 1] = {
      'steps': 4520,
      'gym_min': 35,
      'sports_min': 20,
      'yoga_min': 15,
      'exercises_data': <String, dynamic>{},
      'gym_data': <String, dynamic>{'treadmill': 20},
      'yoga_data': <String, dynamic>{'surya_namaskar': 10},
      'sports_data': <String, dynamic>{'football': 20},
    };
    return list;
  }

  final sampleProfile = <String, dynamic>{
    'nickname': 'AGENT',
    'bmi': 22.4,
    'weight': 70,
    'goal': 'KEEP FIT',
  };

  final sampleTargets = <String, double>{
    'steps': 10000,
    'gym_min': 60,
    'sports_min': 60,
    'yoga_min': 30,
  };

  Future<void> verifyScreenConfiguration(
    WidgetTester tester, {
    required Size size,
    required double textScale,
    required String label,
  }) async {
    final List<FlutterErrorDetails> errors = [];
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      errors.add(details);
    };

    try {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(textScale),
              padding: const EdgeInsets.only(top: 24, bottom: 16),
            ),
            child: ActivityTrackingPage(
              initialMonthData: buildSampleMonthData(),
              initialUserProfile: sampleProfile,
              initialUserTargets: sampleTargets,
              skipInitialFetches: true,
            ),
          ),
        ),
      );

      // Pump a couple of frames so LayoutBuilder and animations render cleanly
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        errors,
        isEmpty,
        reason: 'Unexpected Flutter errors on $label ($size, scale $textScale): ${errors.map((e) => e.exceptionAsString()).join('; ')}',
      );

      // 1. AGENT heading is visible and rendered on a single line
      final agentFinder = find.text('AGENT');
      expect(agentFinder, findsOneWidget, reason: 'AGENT missing on $label');
      final RenderParagraph agentRender =
          tester.renderObject<RenderParagraph>(agentFinder);
      expect(
        agentRender.text.toPlainText(),
        'AGENT',
      );
      expect(
        agentRender.getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 5),
        ).length,
        1,
        reason: 'AGENT wrapped onto multiple lines on $label (scale $textScale)',
      );
      final Rect agentRect = tester.getRect(agentFinder);
      expect(agentRect.right <= size.width, isTrue, reason: 'AGENT clipped on right on $label');
      expect(agentRect.left >= 0, isTrue, reason: 'AGENT clipped on left on $label');

      // 2. BMI, WEIGHT, and GOAL are completely visible within screen bounds
      for (final text in ['BMI', '22.4', 'WEIGHT', '70 KG', 'GOAL', 'KEEP FIT']) {
        final finder = find.text(text);
        expect(finder, findsOneWidget, reason: '$text missing on $label');
        final rect = tester.getRect(finder);
        expect(rect.left >= 0 && rect.right <= size.width, isTrue,
            reason: '$text extends outside screen width on $label: $rect');
      }

      // 3. Activity circle CustomPaint exists and is proportional
      final circlePaintFinder = find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is SpiralRingPainter,
      );
      expect(circlePaintFinder, findsOneWidget, reason: 'SpiralRingPainter missing on $label');
      final Rect circleRect = tester.getRect(circlePaintFinder);
      expect(circleRect.width, closeTo(circleRect.height, 0.5));
      expect(circleRect.width, lessThan(220.0), reason: 'Circle should be slightly smaller than 220');
      expect(circleRect.left >= 0 && circleRect.right <= size.width, isTrue);

      // 4. STEPS, GYM, SPORTS, YOGA labels and values fit strictly inside the circle bounds
      final circleStackFinder = find.ancestor(
        of: circlePaintFinder,
        matching: find.byType(Stack),
      ).first;
      for (final item in [
        'STEPS',
        '4520/10000',
        'GYM',
        '35/60m',
        'SPORTS',
        '20/60m',
        'YOGA',
        '15/30m',
      ]) {
        final finder = find.descendant(
          of: circleStackFinder,
          matching: find.text(item),
        );
        expect(finder, findsOneWidget, reason: '$item missing inside circle on $label');
        final Rect textRect = tester.getRect(finder);
        expect(
          textRect.left >= circleRect.left &&
              textRect.right <= circleRect.right &&
              textRect.top >= circleRect.top &&
              textRect.bottom <= circleRect.bottom,
          isTrue,
          reason: '$item ($textRect) extends outside circle ($circleRect) on $label',
        );
      }

      // 5. Verify vertical scrolling works without layout errors
      final scrollFinder = find.byType(SingleChildScrollView).first;
      await tester.drag(scrollFinder, const Offset(0, -250));
      await tester.pump();
      expect(errors, isEmpty, reason: 'Errors after scrolling on $label');
    } finally {
      FlutterError.onError = previousOnError;
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    }
  }

  testWidgets('Compact phone 320px normal and increased font scaling', (tester) async {
    await verifyScreenConfiguration(
      tester,
      size: const Size(320, 640),
      textScale: 1.0,
      label: 'Compact 320x640',
    );
    await verifyScreenConfiguration(
      tester,
      size: const Size(320, 640),
      textScale: 1.4,
      label: 'Compact 320x640 large font',
    );
  });

  testWidgets('Standard phone 360px and 390px normal and increased font scaling', (tester) async {
    await verifyScreenConfiguration(
      tester,
      size: const Size(360, 800),
      textScale: 1.0,
      label: 'Standard 360x800',
    );
    await verifyScreenConfiguration(
      tester,
      size: const Size(360, 800),
      textScale: 1.4,
      label: 'Standard 360x800 large font',
    );
    await verifyScreenConfiguration(
      tester,
      size: const Size(390, 844),
      textScale: 1.0,
      label: 'Standard 390x844',
    );
  });

  testWidgets('Large phone 412px and 440px normal and increased font scaling', (tester) async {
    await verifyScreenConfiguration(
      tester,
      size: const Size(412, 915),
      textScale: 1.0,
      label: 'Large 412x915',
    );
    await verifyScreenConfiguration(
      tester,
      size: const Size(440, 956),
      textScale: 1.4,
      label: 'Large 440x956 large font',
    );
  });

  testWidgets('Large-screen Android tablet 600px and 800px', (tester) async {
    await verifyScreenConfiguration(
      tester,
      size: const Size(600, 960),
      textScale: 1.0,
      label: 'Tablet 600x960',
    );
    await verifyScreenConfiguration(
      tester,
      size: const Size(800, 1280),
      textScale: 1.3,
      label: 'Tablet 800x1280 large font',
    );
  });
}
