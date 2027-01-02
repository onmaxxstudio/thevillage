import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/navigation/village_tab_scroll.dart';

void main() {
  testWidgets('reset the active page without replacing its draft or carousel',
      (tester) async {
    final vertical = ScrollController();
    final horizontal = ScrollController();
    final draft = TextEditingController(text: 'unsent draft');
    ModalRoute<dynamic>? route;

    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      route = ModalRoute.of(context);
      return Scaffold(
        body: Column(children: [
          SizedBox(height: 90, child: ListView(
            controller: horizontal,
            scrollDirection: Axis.horizontal,
            children: const [SizedBox(width: 1600)],
          )),
          Expanded(child: ListView(
            controller: vertical,
            children: [
              TextField(controller: draft),
              const SizedBox(height: 1800),
            ],
          )),
        ]),
      );
    })));
    vertical.jumpTo(420);
    horizontal.jumpTo(250);
    await tester.pump();

    resetVillageRouteScroll(route);
    await tester.pump();
    expect(vertical.offset, 0);
    expect(horizontal.offset, 250);
    expect(draft.text, 'unsent draft');

    // The very same mounted route can be selected again.
    vertical.jumpTo(300);
    resetVillageRouteScroll(route);
    await tester.pump();
    expect(vertical.offset, 0);
    expect(draft.text, 'unsent draft');

    await tester.pumpWidget(const SizedBox.shrink());
    vertical.dispose();
    horizontal.dispose();
    draft.dispose();
  });

  testWidgets('hidden sections and routes remain unchanged for internal back',
      (tester) async {
    final visible = ScrollController();
    final hidden = ScrollController();
    final second = ScrollController();
    final navigator = GlobalKey<NavigatorState>();
    ModalRoute<dynamic>? root;
    ModalRoute<dynamic>? detail;
    Widget list(ScrollController controller) => ListView(
      controller: controller,
      children: const [SizedBox(height: 1800)],
    );

    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigator,
      home: Builder(builder: (context) {
        root = ModalRoute.of(context);
        return Scaffold(body: IndexedStack(
          index: 0,
          children: [list(visible), list(hidden)],
        ));
      }),
    ));
    visible.jumpTo(300);
    hidden.jumpTo(400);
    await tester.pump();
    resetVillageRouteScroll(root);
    await tester.pump();
    expect(visible.offset, 0);
    expect(hidden.offset, 400);

    visible.jumpTo(250);
    navigator.currentState!.push(MaterialPageRoute<void>(
      builder: (context) {
        detail = ModalRoute.of(context);
        return Scaffold(body: list(second));
      },
    ));
    await tester.pumpAndSettle();
    second.jumpTo(500);
    resetVillageRouteScroll(root);
    resetVillageRouteScroll(detail);
    await tester.pump();
    expect(second.offset, 0);
    expect(visible.offset, 250);

    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(visible.offset, 250);
    expect(hidden.offset, 400);

    await tester.pumpWidget(const SizedBox.shrink());
    visible.dispose();
    hidden.dispose();
    second.dispose();
  });
}
