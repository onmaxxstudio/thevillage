import 'dart:async';

import 'package:ask_the_village/navigation/deferred_village_app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('member shell loads once and is shown only when ready',
      (tester) async {
    final pending = Completer<Widget>();
    var calls = 0;
    Future<Widget> load() {
      calls++;
      return pending.future;
    }

    final shell = MaterialApp(home: DeferredVillageAppShell(load: load));
    await tester.pumpWidget(shell);
    expect(find.text('Opening your Village…'), findsOneWidget);
    expect(calls, 1);
    await tester.pumpWidget(shell);
    expect(calls, 1);
    pending.complete(const Text('Member content'));
    await tester.pumpAndSettle();
    expect(find.text('Member content'), findsOneWidget);
    expect(find.text('Opening your Village…'), findsNothing);
  });

  testWidgets('a failed chunk can be retried without recreating the route',
      (tester) async {
    var calls = 0;
    Future<Widget> load() async {
      if (++calls == 1) throw StateError('network');
      return const Text('Member content');
    }

    await tester.pumpWidget(
      MaterialApp(home: DeferredVillageAppShell(load: load)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('Member content'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
  });
}
