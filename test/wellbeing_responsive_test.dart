import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:setmefit/pages/wellbeing_ui.dart';

void main() {
  final DateTime now = DateTime.now();

  List<Map<String, dynamic>> buildSampleLogs() {
    final List<Map<String, dynamic>> logs = [];
    for (int i = 6; i >= 0; i--) {
      final d = now.subtract(Duration(days: i));
      logs.add({
        'log_date': DateFormat('yyyy-MM-dd').format(d),
        'sleep_hours': i == 0 ? 7.5 : 6.0 + (i % 3),
        'meditation_min': i == 0 ? 20 : 10 + i * 2,
        'music_min': i == 0 ? 35 : 15 + i * 3,
        'happiness_mood': i == 0 ? 'Heartbroken' : (i.isEven ? 'Happy' : 'Normal'),
        'hobby_level': i == 0 ? 'Developing' : 'Exploring',
      });
    }
    return logs;
  }

  Future<void> pumpWellbeing(
    WidgetTester tester, {
    required Size size,
    double textScale = 1.0,
    bool withLogs = true,
  }) async {
    final List<FlutterErrorDetails> errors = [];
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      errors.add(details);
    };
    addTearDown(() => FlutterError.onError = previousOnError);

    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    try {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(textScale),
              padding: size.width < 600
                  ? const EdgeInsets.only(top: 24, bottom: 16)
                  : EdgeInsets.zero,
            ),
            child: WellbeingPage(
              initialLogs: withLogs ? buildSampleLogs() : const [],
              initialTargetSleep: 8.0,
              skipInitialFetches: true,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    } finally {
      FlutterError.onError = previousOnError;
    }

    expect(
      errors,
      isEmpty,
      reason:
          'Unexpected Flutter errors at $size (scale $textScale): ${errors.map((e) => e.exceptionAsString()).join('; ')}',
    );
  }

  group('WellbeingPage responsive layout checks', () {
    for (final size in const [
      Size(320, 640),
      Size(360, 780),
      Size(390, 844),
      Size(1280, 800),
    ]) {
      testWidgets('all sections fit cleanly without overlap at ${size.width}x${size.height}', (tester) async {
        await pumpWellbeing(tester, size: size);
        final bool isMobile = size.width < 600;

        // 1. Header & Navigation
        final titleFinder = find.textContaining('MENTAL WELL BEING');
        final scribbleFinder = find.text('SCRIBBLE');
        final arcadeFinder = find.text('ARCADE');
        expect(titleFinder, findsOneWidget);
        expect(scribbleFinder, findsOneWidget);
        expect(arcadeFinder, findsOneWidget);

        final Rect titleRect = tester.getRect(titleFinder);
        final Rect scribbleRect = tester.getRect(scribbleFinder);
        final Rect arcadeRect = tester.getRect(arcadeFinder);
        expect(titleRect.left >= 0, isTrue);
        expect(titleRect.right <= scribbleRect.left, isTrue,
            reason: 'Header title overlapped SCRIBBLE button at $size');
        expect(arcadeRect.right <= size.width, isTrue,
            reason: 'ARCADE button clipped on right at $size');

        // 2. Date Selector
        final String dayText = '${now.day}';
        expect(find.text(dayText), findsWidgets);

        // 3. Wellness Orbit: all 5 planets visible & within screen bounds across rotation angles
        for (final pumpDuration in const [
          Duration.zero,
          Duration(milliseconds: 3500),
          Duration(milliseconds: 7000),
          Duration(milliseconds: 10500),
        ]) {
          if (pumpDuration > Duration.zero) {
            await tester.pump(pumpDuration);
          }
          for (final label in const ['SLEEP', 'ZEN', 'SONIC', 'MOOD', 'HOBBY']) {
            final labelFinder = find.text(label);
            // Label appears in orbit AND in trend tabs
            expect(labelFinder, findsAtLeastNWidgets(2),
                reason: 'Planet/tab $label missing at $size');
            final Rect orbitPlanetRect = tester.getRect(labelFinder.first);
            expect(orbitPlanetRect.left >= 0, isTrue,
                reason: 'Orbit planet $label extended past left edge at $size ($pumpDuration)');
            expect(orbitPlanetRect.right <= size.width, isTrue,
                reason: 'Orbit planet $label extended past right edge at $size ($pumpDuration)');
          }

          for (final valStr in const ['7.5 HR', '20 MIN', '35 MIN', 'HEARTBROKEN', 'DEVELOPING']) {
            final valFinder = find.text(valStr);
            expect(valFinder, findsAtLeastNWidgets(1),
                reason: 'Planet value $valStr missing at $size');
            final Rect valRect = tester.getRect(valFinder.first);
            expect(valRect.left >= 0, isTrue,
                reason: 'Planet value $valStr clipped left at $size');
            expect(valRect.right <= size.width, isTrue,
                reason: 'Planet value $valStr clipped right at $size');
          }
        }

        // 4. Seven-Day Biometric Trend tabs fit within screen
        for (final tab in const ['SLEEP', 'ZEN', 'SONIC', 'MOOD', 'HOBBY']) {
          final Rect tabRect = tester.getRect(find.text(tab).last);
          expect(tabRect.left >= 0, isTrue);
          expect(tabRect.right <= size.width, isTrue,
              reason: 'Trend tab $tab overflowed right edge at $size');
        }

        // 5. Sleep Logging and Ghost Speech Bubble in upper-right do not overlap
        final enterLogFinder = find.text('| Enter Log ');
        final goalFinder = find.text('GOAL: 8.0 HR');
        final bubbleTextFinder = find.text('YAY');
        final cloudPaintFinder = find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is ThinkingCloudPainter,
        );
        expect(enterLogFinder, findsOneWidget);
        expect(goalFinder, findsOneWidget);
        expect(bubbleTextFinder, findsOneWidget);
        expect(cloudPaintFinder, findsOneWidget);

        final Rect enterLogRect = tester.getRect(enterLogFinder);
        final Rect goalRect = tester.getRect(goalFinder);
        final Rect bubbleRect = tester.getRect(cloudPaintFinder);
        expect(enterLogRect.right <= bubbleRect.left, isTrue,
            reason: 'Speech bubble overlapped Enter Log at $size');
        expect(goalRect.right <= bubbleRect.left, isTrue,
            reason: 'Speech bubble overlapped GOAL text at $size');
        expect(bubbleRect.left >= 0, isTrue);
        expect(bubbleRect.right <= size.width, isTrue);

        // 6. Biometric Chart fits inside screen width and sits below speech bubble
        final chartFinder = find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is MetricLinePainter,
        );
        expect(chartFinder, findsOneWidget);
        final Rect chartRect = tester.getRect(chartFinder);
        expect(bubbleRect.bottom <= chartRect.top, isTrue,
            reason: 'Speech bubble overlapped biometric chart at $size');
        expect(chartRect.left >= 0, isTrue);
        expect(chartRect.right <= size.width, isTrue,
            reason: 'Biometric chart overflowed width at $size');

        // 7. Live Track button fits within screen width
        final trackFinder = find.text('TRACK ACTIVITY');
        await tester.ensureVisible(trackFinder);
        await tester.pump();
        final Rect trackRect = tester.getRect(trackFinder);
        expect(trackRect.left >= 0, isTrue);
        expect(trackRect.right <= size.width, isTrue);

        if (isMobile) {
          expect(bubbleRect.width <= 154.0, isTrue,
              reason: 'Mobile bubble should be 30-40% smaller than desktop (was ${bubbleRect.width})');
        }
      });
    }

    testWidgets('empty-data Ghost cloud is 30-40% smaller on mobile 320/360/390 and unchanged on desktop', (tester) async {
      await pumpWellbeing(tester, size: const Size(1280, 800), withLogs: false);
      final cloudFinder = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is ThinkingCloudPainter,
      );
      expect(find.text('No data? Are we even friends? Log something!'), findsOneWidget);
      final Size desktopCloudSize = tester.getSize(cloudFinder);
      expect(desktopCloudSize.width, closeTo(220.0, 0.1));

      for (final mobileSize in const [
        Size(320, 640),
        Size(360, 780),
        Size(390, 844),
      ]) {
        await pumpWellbeing(tester, size: mobileSize, withLogs: false);
        expect(find.text('No data? Are we even friends? Log something!'), findsOneWidget);

        final Rect cloudRect = tester.getRect(cloudFinder);
        final Rect goalRect = tester.getRect(find.text('GOAL: 8.0 HR'));
        final Rect enterLogRect = tester.getRect(find.text('| Enter Log '));
        final Rect chartRect = tester.getRect(
          find.byWidgetPredicate((w) => w is CustomPaint && w.painter is MetricLinePainter),
        );

        // Mobile cloud width is 30-40% smaller than desktop 220 px (132..154 px)
        expect(cloudRect.width, inInclusiveRange(130.0, 154.0),
            reason: 'Cloud width ${cloudRect.width} out of 30-40% smaller target on $mobileSize');
        expect(cloudRect.height, lessThan(desktopCloudSize.height * 0.85),
            reason: 'Cloud height ${cloudRect.height} should be meaningfully smaller than desktop ${desktopCloudSize.height}');

        // Upper-right placement with zero overlap with GOAL, Enter Log, or Chart
        expect(goalRect.right <= cloudRect.left, isTrue,
            reason: 'Cloud overlapped GOAL text on $mobileSize');
        expect(enterLogRect.right <= cloudRect.left, isTrue,
            reason: 'Cloud overlapped Enter Log on $mobileSize');
        expect(cloudRect.bottom <= chartRect.top, isTrue,
            reason: 'Cloud overlapped biometric chart on $mobileSize');
      }
    });

    testWidgets('handles 1.3x text scaling on 360x780 without errors', (tester) async {
      await pumpWellbeing(tester, size: const Size(360, 780), textScale: 1.3);
      expect(find.textContaining('MENTAL WELL BEING'), findsOneWidget);
      expect(find.text('| Enter Log '), findsOneWidget);
      expect(find.text('TRACK ACTIVITY'), findsOneWidget);
    });

    testWidgets('tabs switch metrics and edit dialog opens cleanly at 320px', (tester) async {
      await pumpWellbeing(tester, size: const Size(320, 640));

      // Switch through all tabs and verify chart + insight update cleanly
      await tester.tap(find.text('MOOD').last);
      await tester.pump();
      expect(find.text('HUG'), findsOneWidget);

      await tester.tap(find.text('HOBBY').last);
      await tester.pump();
      expect(find.text('GROW'), findsOneWidget);

      await tester.tap(find.text('ZEN').last);
      await tester.pump();
      expect(find.text('CHILL'), findsOneWidget);

      await tester.tap(find.text('SONIC').last);
      await tester.pump();
      expect(find.text('VIBE'), findsOneWidget);

      await tester.tap(find.text('SLEEP').last);
      await tester.pump();
      expect(find.text('YAY'), findsOneWidget);

      // Open edit log dialog on today's date
      await tester.tap(find.byIcon(Icons.edit_square));
      await tester.pump();
      expect(find.text('UPDATE SLEEP'), findsOneWidget);
      await tester.tap(find.text('CANCEL'));
      await tester.pump();
      expect(find.text('UPDATE SLEEP'), findsNothing);
    });
  });
}
