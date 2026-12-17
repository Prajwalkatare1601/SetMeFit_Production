import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setmefit/pages/home_page.dart';
import 'package:setmefit/providers/health_score_engine.dart';
import 'package:setmefit/providers/profile_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final fakeClient = SupabaseClient(
    'https://szjnitnglsxsneqvrrci.supabase.co',
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InN6am5pdG5nbHN4c25lcXZycmNpIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUwMDQxNDAsImV4cCI6MjExMDU4MDE0MH0.P3WdaQ3gUGijHG2NjgnUqYkOXLGJnEEdOX-NYLjR5-8',
  );

  String extractRichText(WidgetTester tester) {
    final richFinder = find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().startsWith('Hello,'),
    );
    expect(richFinder, findsOneWidget);
    return tester.widget<RichText>(richFinder).text.toPlainText();
  }

  Widget buildTestApp({
    required Future<Map<String, dynamic>?> Function(String userId) fetchProfile,
    Stream<String?>? authStream,
    void Function(UserProfileNotifier notifier)? onNotifierCreated,
  }) {
    return ProviderScope(
      overrides: [
        authUserIdProvider.overrideWith(
          (ref) => authStream ?? Stream.value('user-a'),
        ),
        healthDataStreamProvider.overrideWith((ref) => Stream.value({})),
        initialHealthScoreProvider.overrideWith((ref) async => 650.0),
        userTargetsStreamProvider.overrideWith((ref) => Stream.value({})),
        userProfileProvider.overrideWith((ref) {
          final n = UserProfileNotifier(
            ref,
            client: fakeClient,
            fetchOverride: fetchProfile,
          );
          onNotifierCreated?.call(n);
          return n;
        }),
      ],
      child: const MaterialApp(
        home: HomePage(),
      ),
    );
  }

  testWidgets('Home greeting shows loading indicator instead of USER while loading', (tester) async {
    final completer = Completer<Map<String, dynamic>?>();
    await tester.pumpWidget(
      buildTestApp(
        fetchProfile: (_) => completer.future,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));

    final text = extractRichText(tester);
    expect(text.contains('USER'), isFalse);
    expect(text.contains('AGENT'), isFalse);
    expect(find.byType(CircularProgressIndicator), findsWidgets);

    completer.complete({'id': 'user-a', 'nickname': 'Vishal'});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(extractRichText(tester), 'Hello, Vishal! 😊👋');
  });

  testWidgets('Home greeting shows registered nickname from profiles table', (tester) async {
    await tester.pumpWidget(
      buildTestApp(
        fetchProfile: (_) async => {
          'id': 'user-a',
          'first_name': 'Vishal',
          'nickname': 'Vishal',
        },
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(extractRichText(tester), 'Hello, Vishal! 😊👋');
  });

  testWidgets('Home greeting falls back to "there" when nickname is missing or errored', (tester) async {
    await tester.pumpWidget(
      buildTestApp(
        fetchProfile: (_) async => {
          'id': 'user-a',
          'first_name': 'Someone',
          'nickname': '',
        },
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(extractRichText(tester), 'Hello, there! 😊👋');

    await tester.pumpWidget(
      buildTestApp(
        fetchProfile: (_) async => throw Exception('network down'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(extractRichText(tester), 'Hello, there! 😊👋');
  });

  testWidgets('Home greeting updates immediately on nickname change and user switch', (tester) async {
    late UserProfileNotifier notifier;
    final authCtrl = StreamController<String?>();
    addTearDown(authCtrl.close);

    final dbByUid = {
      'user-a': {'id': 'user-a', 'nickname': 'Vishal'},
      'user-b': {'id': 'user-b', 'nickname': 'Luna'},
    };

    await tester.pumpWidget(
      buildTestApp(
        authStream: authCtrl.stream,
        fetchProfile: (uid) async => dbByUid[uid],
        onNotifierCreated: (n) => notifier = n,
      ),
    );
    authCtrl.add('user-a');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(extractRichText(tester), 'Hello, Vishal! 😊👋');

    // Simulate ProfilePage updating nickname
    notifier.updateNicknameLocally('Nova');
    await tester.pump();
    expect(extractRichText(tester), 'Hello, Nova! 😊👋');

    // Simulate logout -> login as user-b (must never keep user-a's nickname)
    authCtrl.add(null);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(extractRichText(tester), 'Hello, there! 😊👋');

    authCtrl.add('user-b');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(extractRichText(tester), 'Hello, Luna! 😊👋');
  });
}
