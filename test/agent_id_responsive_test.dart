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
  }) {
    expect(tester.takeException(), isNull);

    expect(find.text("AGENT'S ID (PRIVATE TO YOU)"), findsOneWidget);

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

    final avatarNameRect = tester.getRect(find.text('ISHIKA VERMA'));
    final scoreHeadingRect = tester.getRect(find.text('HEALTH SCORE'));
    final medalRect = tester.getRect(find.byIcon(Icons.workspace_premium));
    final scoreNumRect = tester.getRect(find.text('650'));

    final ageLabelRect = tester.getRect(find.text('Age'));
    final genderLabelRect = tester.getRect(find.text('Gender'));
    final heightLabelRect = tester.getRect(find.text('Height'));
    final weightLabelRect = tester.getRect(find.text('Weight'));
    final bmiLabelRect = tester.getRect(find.text('BMI'));
    final goalLabelRect = tester.getRect(find.text('Goal'));

    final ageValRect = tester.getRect(find.text('26'));
    final genderValRect = tester.getRect(find.text('Female'));
    final heightValRect = tester.getRect(find.text('168 cm'));
    final weightValRect = tester.getRect(find.text('58 Kg'));
    final bmiValRect = tester.getRect(find.text('20.5'));
    final goalValRect = tester.getRect(find.text(goal));

    // Top section: Avatar on left, Health Score heading above medal on right.
    expect(scoreHeadingRect.center.dx, greaterThan(avatarNameRect.center.dx));
    expect(medalRect.center.dx, greaterThan(avatarNameRect.center.dx));
    expect(scoreHeadingRect.bottom, lessThanOrEqualTo(medalRect.top + 0.01));
    expect(scoreHeadingRect.overlaps(medalRect), isFalse);
    expect(scoreHeadingRect.overlaps(scoreNumRect), isFalse);
    expect(avatarNameRect.overlaps(scoreHeadingRect), isFalse);
    expect(avatarNameRect.overlaps(medalRect), isFalse);

    // Health Score stays strictly above Gender.
    expect(medalRect.bottom, lessThanOrEqualTo(genderLabelRect.top));

    // Two-column pairing: Age|Gender, Height|Weight, BMI|Goal.
    expect((ageLabelRect.top - genderLabelRect.top).abs(), lessThanOrEqualTo(1.0));
    expect((heightLabelRect.top - weightLabelRect.top).abs(), lessThanOrEqualTo(1.0));
    expect((bmiLabelRect.top - goalLabelRect.top).abs(), lessThanOrEqualTo(1.0));

    // Left column vertical order: Age -> Height -> BMI.
    expect(ageValRect.bottom, lessThan(heightLabelRect.top));
    expect(heightValRect.bottom, lessThan(bmiLabelRect.top));
    expect((ageLabelRect.center.dx - heightLabelRect.center.dx).abs(), lessThanOrEqualTo(1.5));
    expect((heightLabelRect.center.dx - bmiLabelRect.center.dx).abs(), lessThanOrEqualTo(1.5));

    // Right column vertical order: Gender -> Weight -> Goal.
    expect(genderValRect.bottom, lessThan(weightLabelRect.top));
    expect(weightValRect.bottom, lessThan(goalLabelRect.top));
    expect((genderLabelRect.center.dx - weightLabelRect.center.dx).abs(), lessThanOrEqualTo(1.5));
    expect((weightLabelRect.center.dx - goalLabelRect.center.dx).abs(), lessThanOrEqualTo(1.5));

    // No horizontal overlap between columns.
    expect(ageValRect.overlaps(genderValRect), isFalse);
    expect(heightValRect.overlaps(weightValRect), isFalse);
    expect(bmiValRect.overlaps(goalValRect), isFalse);
  }

  for (final width in [320.0, 360.0, 390.0, 412.0, 440.0]) {
    testWidgets('Agent ID card 2-column layout renders cleanly at ${width.toInt()}px normal font scale (1.0x)', (tester) async {
      await pumpProfileAtViewport(
        tester,
        logicalWidth: width,
        logicalHeight: 900,
        fontScale: 1.0,
        goal: 'Not Selected',
      );
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -250));
      await tester.pump();
      verifyAgentIdLayout(tester, width, goal: 'Not Selected');
    });

    testWidgets('Agent ID card 2-column layout renders cleanly at ${width.toInt()}px increased font scale (1.4x)', (tester) async {
      await pumpProfileAtViewport(
        tester,
        logicalWidth: width,
        logicalHeight: 900,
        fontScale: 1.4,
        goal: 'Maintain Weight',
      );
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -250));
      await tester.pump();
      verifyAgentIdLayout(tester, width, goal: 'Maintain Weight');
    });
  }

  testWidgets('Agent ID card accommodates Gain Weight and Lose Weight cleanly at 360px', (tester) async {
    for (final goal in ['Gain Weight', 'Lose Weight']) {
      await pumpProfileAtViewport(
        tester,
        logicalWidth: 360,
        logicalHeight: 900,
        fontScale: 1.0,
        goal: goal,
      );
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -250));
      await tester.pump();
      verifyAgentIdLayout(tester, 360, goal: goal);
    }
  });
}
