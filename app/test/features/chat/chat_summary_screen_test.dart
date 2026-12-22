import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/features/chat/chat_api.dart';
import 'package:viaggio/features/chat/chat_summary_screen.dart';

import 'chat_fakes.dart';

void main() {
  late FakeChatApi api;

  setUp(() => api = FakeChatApi());

  Future<void> pump(WidgetTester t) async {
    final router = GoRouter(
      initialLocation: '/chat/summary/s1',
      routes: [
        GoRoute(
          path: '/chat/summary/:sessionId',
          builder: (_, s) =>
              ChatSummaryScreen(sessionId: s.pathParameters['sessionId']!),
        ),
        GoRoute(path: '/today', builder: (_, _) => const Text('at /today')),
      ],
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [chatApiProvider.overrideWithValue(api)],
        child: MaterialApp.router(
          theme: buildTheme(RegionPalette.rome),
          routerConfig: router,
        ),
      ),
    );
    await t.pump();
  }

  testWidgets('waits for the summary, then shows words and corrections', (
    t,
  ) async {
    await pump(t);
    expect(find.text('Giulia is writing your summary…'), findsOneWidget);

    api.session('s1').add(const ChatSessionDoc(status: 'started'));
    await t.pump();
    expect(find.text('Giulia is writing your summary…'), findsOneWidget);

    api
        .session('s1')
        .add(
          const ChatSessionDoc(
            status: 'ended',
            summaryWritten: true,
            summary: ChatSummary(
              usedWords: [
                UsedWord(id: 'w_grazie', italian: 'grazie', english: 'thanks'),
              ],
              corrections: [
                Correction(said: 'Io chiamo Emre', better: 'Mi chiamo Emre'),
              ],
            ),
          ),
        );
    await t.pump();
    expect(find.text('grazie'), findsOneWidget);
    expect(find.text('Io chiamo Emre'), findsOneWidget);
    expect(find.text('Mi chiamo Emre'), findsOneWidget);

    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(find.text('at /today'), findsOneWidget);
  });

  testWidgets('times out after ~20 s with a Continue button', (t) async {
    await pump(t);
    await t.pump(const Duration(seconds: 21));
    expect(find.byKey(const ValueKey('summary-timeout')), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
  });

  testWidgets('a session without a summary says so', (t) async {
    await pump(t);
    api
        .session('s1')
        .add(const ChatSessionDoc(status: 'empty', summaryWritten: true));
    await t.pump();
    expect(find.byKey(const ValueKey('summary-none')), findsOneWidget);
  });
}
