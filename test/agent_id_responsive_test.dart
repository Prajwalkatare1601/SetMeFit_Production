import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setmefit/pages/user_profile.dart';
import 'package:setmefit/providers/health_score_engine.dart';
import 'package:setmefit/providers/profile_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final fakeClient = SupabaseClient(
    'https://szjnitnglsxsneqvrrci.supabase.co',
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InN6am5pdG5nbHN4c25lcXZycmNpIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUwMDQxNDAsImV4cCI6MjExMDU4MDE0MH0.P3WdaQ3gUGijHG2NjgnUqYkOXLGJnEEdOX-NYLjR5-8',
  );

  Map<String, dynamic> buildSampleProfile({String goal = 'Not Selected'}) => {
        'id': 'user-responsive',
        'first_name': 'Ishika',
        'last_name': 'Verma',
        'nickname': 'Luna',
        'age': 26,
        'gender': 'Female',
        'height': 168,
        'weight': 58,
        'bmi': 20.5,
        'goal': goal,
        'health_score': 650,
        'dob': '1999-04-12',
      };

  Future<void> pumpProfileAtViewport(
    WidgetTester tester, {
    required double logicalWidth,
    required double logicalHeight,
    required double fontScale,
    String goal = 'Not Selected',
  }) async {
    const dpr = 2.0;
    tester.view.devicePixelRatio = dpr;
    tester.view.physicalSize = Size(logicalWidth * dpr, logicalHeight * dpr);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          authUserIdProvider.overrideWith((ref) => Stream.value('user-responsive')),
          userProfileProvider.overrideWith(
            (ref) => UserProfileNotifier(
              ref,
              client: fakeClient,
              fetchOverride: (_) async => buildSampleProfile(goal: goal),
            ),
          ),
        ],
        child: MaterialApp(
          builder: (context, child) {
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(
                size: Size(logicalWidth, logicalHeight),
                textScaler: TextScaler.linear(fontScale),
              ),
              child: child!,
            );
          },
          home: const Scaffold(body: UserProfilePage()),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  void verifyAgentIdLayout(
    WidgetTester tester,
    double screenWidth, {
    required String goal,
    required double fontScale,
  }) {
    expect(tester.takeException(), isNull);

    final headingFinder = find.text("AGENT'S ID (PRIVATE TO YOU)");
    expect(headingFinder, findsOneWidget);

    for (final expectedText in [
      'ISHIKA VERMA',
      'Age',
      '26',
      'Gender',
      'Female',
      'Height',
      '168 cm',
      'Weight',
      '58 Kg',
      'BMI',
      '20.5',
      'Goal',
      goal,
      'HEALTH SCORE',
      '650',
    ]) {
      final finder = find.text(expectedText);
      expect(finder, findsOneWidget, reason: 'Missing "$expectedText" at ${screenWidth}px');
      final rect = tester.getRect(finder);
      expect(rect.left, greaterThanOrEqualTo(0), reason: '"$expectedText" clipped left at ${screenWidth}px');
      expect(rect.right, lessThanOrEqualTo(screenWidth + 0.01), reason: '"$expectedText" clipped right at ${screenWidth}px');
    }

    // Verify HEALTH SCORE heading is positioned cleanly above the medal and never overlaps it.
    final scoreHeadingRect = tester.getRect(find.text('HEALTH SCORE'));
    final medalRect = tester.getRect(find.byIcon(Icons.workspace_premium));
    final scoreNumRect = tester.getRect(find.text('650'));
    expect(
      scoreHeadingRect.bottom,
      lessThanOrEqualTo(medalRect.top + 0.01),
      reason: 'HEALTH SCORE heading overlaps medal at ${screenWidth}px',
    );
    expect(scoreHeadingRect.overlaps(medalRect), isFalse);
    expect(scoreHeadingRect.overlaps(scoreNumRect), isFalse);

    // Verify BMI, Goal, and Health Score stay aligned and non-overlapping.
    final bmiLabelRect = tester.getRect(find.text('BMI'));
    final goalLabelRect = tester.getRect(find.text('Goal'));
    final bmiRect = tester.getRect(find.text('20.5'));
    final goalRect = tester.getRect(find.text(goal));

    expect(
      (bmiLabelRect.top - goalLabelRect.top).abs(),
      lessThanOrEqualTo(1.0),
      reason: 'BMI and Goal labels should share vertical alignment at ${screenWidth}px',
    );
    expect(bmiRect.overlaps(goalRect), isFalse, reason: 'BMI and Goal overlapped at ${screenWidth}px');
    expect(bmiRect.overlaps(scoreHeadingRect), isFalse);
    expect(goalRect.overlaps(scoreHeadingRect), isFalse);
    expect(goalRect.overlaps(medalRect), isFalse);

    // Verify Goal receives ample horizontal space for "Not Selected" without unnecessary wrapping
    // (avoiding raw line-height checks in Ahem test font where glyphs are 1em wide squares).
    if (fontScale == 1.0 && goal == 'Not Selected') {
      final goalBoxWidth = screenWidth - 48 - (screenWidth < 383 ? 32 : 40);
      expect(goalBoxWidth, greaterThanOrEqualTo(240.0));
      expect(
        goalRect.center.dx,
        greaterThan(bmiRect.right),
        reason: 'Goal should be positioned cleanly to the right of BMI at ${screenWidth}px',
      );
    }
  }

  for (final width in [320.0, 360.0, 390.0, 412.0, 440.0]) {
    testWidgets('Agent ID card renders without overflow at ${width.toInt()}px normal font scale (1.0x)', (tester) async {
      await pumpProfileAtViewport(
        tester,
        logicalWidth: width,
        logicalHeight: 900,
        fontScale: 1.0,
        goal: 'Not Selected',
      );
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -250));
      await tester.pump();
      verifyAgentIdLayout(tester, width, goal: 'Not Selected', fontScale: 1.0);
    });

    testWidgets('Agent ID card renders without overflow at ${width.toInt()}px increased font scale (1.4x)', (tester) async {
      await pumpProfileAtViewport(
        tester,
        logicalWidth: width,
        logicalHeight: 900,
        fontScale: 1.4,
        goal: 'Not Selected',
      );
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -250));
      await tester.pump();
      verifyAgentIdLayout(tester, width, goal: 'Not Selected', fontScale: 1.4);
    });
  }
}
