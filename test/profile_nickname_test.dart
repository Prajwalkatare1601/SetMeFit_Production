import 'dart:async';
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

  Widget buildTestProfile({
    required Future<Map<String, dynamic>?> Function(String userId) fetchProfile,
    Stream<String?>? authStream,
    void Function(UserProfileNotifier notifier)? onNotifierCreated,
  }) {
    return ProviderScope(
      key: UniqueKey(),
      overrides: [
        authUserIdProvider.overrideWith(
          (ref) => authStream ?? Stream.value('user-a'),
        ),
        userProfileProvider.overrideWith((ref) {
          final notifier = UserProfileNotifier(
            ref,
            client: fakeClient,
            fetchOverride: fetchProfile,
          );
          onNotifierCreated?.call(notifier);
          return notifier;
        }),
      ],
      child: const MaterialApp(
        home: Scaffold(body: UserProfilePage()),
      ),
    );
  }

  testWidgets('Profile heading never shows YOUR_USER_NAME while loading and renders nickname once loaded', (tester) async {
    final completer = Completer<Map<String, dynamic>?>();
    await tester.pumpWidget(
      buildTestProfile(fetchProfile: (_) => completer.future),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));

    expect(find.text('YOUR_USER_NAME'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsWidgets);

    completer.complete({
      'id': 'user-a',
      'first_name': 'Vishal',
      'last_name': 'Sharma',
      'nickname': 'Vishal',
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));

    expect(find.text('YOUR_USER_NAME'), findsNothing);
    expect(find.text('Vishal'), findsOneWidget);
    expect(find.text('VISHAL SHARMA'), findsOneWidget);
  });

  testWidgets('Profile heading updates immediately when nickname changes', (tester) async {
    late UserProfileNotifier notifier;
    await tester.pumpWidget(
      buildTestProfile(
        fetchProfile: (_) async => {
          'id': 'user-a',
          'first_name': 'Aarav',
          'last_name': 'Rao',
          'nickname': 'Apex',
        },
        onNotifierCreated: (n) => notifier = n,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.text('Apex'), findsOneWidget);
    expect(find.text('YOUR_USER_NAME'), findsNothing);

    notifier.updateNicknameLocally('Nova');
    await tester.pump();

    expect(find.text('Apex'), findsNothing);
    expect(find.text('Nova'), findsOneWidget);
  });

  testWidgets('Profile heading isolates nicknames across multiple accounts and logout/login', (tester) async {
    final authCtrl = StreamController<String?>();
    addTearDown(authCtrl.close);

    final dbByUid = {
      'user-1': {
        'id': 'user-1',
        'first_name': 'Ishika',
        'last_name': 'Verma',
        'nickname': 'Luna',
      },
      'user-2': {
        'id': 'user-2',
        'first_name': 'Rohan',
        'last_name': 'Mehta',
        'nickname': 'Titan',
      },
    };

    await tester.pumpWidget(
      buildTestProfile(
        authStream: authCtrl.stream,
        fetchProfile: (uid) async => dbByUid[uid],
      ),
    );

    authCtrl.add('user-1');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('Luna'), findsOneWidget);
    expect(find.text('YOUR_USER_NAME'), findsNothing);

    // Logout clears previous user's nickname
    authCtrl.add(null);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('Luna'), findsNothing);
    expect(find.text('AGENT'), findsOneWidget);

    // Login as second user displays second user's nickname
    authCtrl.add('user-2');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('Titan'), findsOneWidget);
    expect(find.text('Luna'), findsNothing);
    expect(find.text('YOUR_USER_NAME'), findsNothing);
  });

  testWidgets('Profile heading falls back safely when nickname is missing or errored', (tester) async {
    await tester.pumpWidget(
      buildTestProfile(
        fetchProfile: (_) async => {
          'id': 'user-a',
          'first_name': 'Maya',
          'last_name': 'Sen',
          'nickname': '',
        },
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('YOUR_USER_NAME'), findsNothing);
    expect(find.text('Maya'), findsOneWidget);

    await tester.pumpWidget(
      buildTestProfile(
        fetchProfile: (_) async => throw Exception('network error'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('YOUR_USER_NAME'), findsNothing);
    expect(find.text('AGENT'), findsOneWidget);
  });
}
