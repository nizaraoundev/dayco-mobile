import 'package:dayco_mobile/features/commercial/presentation/widgets/client_palette.dart';
import 'package:dayco_mobile/features/commercial/presentation/widgets/map_bottom_action_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Widths the bar has to survive, from the smallest phone still sold to a
/// landscape tablet. A row that overflows throws during layout, so any size
/// that does not fit fails the test rather than shipping a red stripe.
const _sizes = <String, Size>{
  'tiny phone (320x640)': Size(320, 640),
  'small phone (360x720)': Size(360, 720),
  'reported device (720x1600 dp ~ 360)': Size(360, 800),
  'large phone (412x915)': Size(412, 915),
  'phone landscape (800x360)': Size(800, 360),
  'tablet portrait (768x1024)': Size(768, 1024),
  'tablet landscape (1024x768)': Size(1024, 768),
};

Widget _host({
  required Size size,
  required bool addMenuOpen,
  required int clientsCount,
  String clientsLabel = 'Liste des clients',
}) {
  return MediaQuery(
    data: MediaQueryData(size: size),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Padding(
                  // Same insets the map page gives it.
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: MapBottomActionBar(
                    clientsLabel: clientsLabel,
                    clientsCount: clientsCount,
                    onOpenClients: () {},
                    onOpenStock: () {},
                    addMenuOpen: addMenuOpen,
                    onToggleAddMenu: () {},
                    onSelectKind: (_) {},
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('MapBottomActionBar lays out without overflowing', () {
    _sizes.forEach((name, size) {
      for (final open in [false, true]) {
        testWidgets('$name, add menu ${open ? 'open' : 'closed'}', (
          tester,
        ) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            _host(size: size, addMenuOpen: open, clientsCount: 128),
          );
          // Let the dial finish unfurling: the entries are widest at the end
          // of the animation, which is when the row is most likely to spill.
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);

          // And the bar really is inside the screen, not merely un-thrown.
          final bar = tester.getRect(find.byType(MapBottomActionBar));
          expect(
            bar.width,
            lessThanOrEqualTo(size.width - 32 + 0.5),
            reason: 'the bar must fit between the page margins',
          );
        });
      }
    });
  });

  testWidgets('drops the labels on a narrow screen rather than clipping them', (
    tester,
  ) async {
    const size = Size(320, 640);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _host(size: size, addMenuOpen: false, clientsCount: 5),
    );

    expect(find.text('Liste des clients'), findsNothing);
    expect(find.text('Stock'), findsNothing);
    // The icons and the count still say what the pills are.
    expect(find.byIcon(Icons.groups_outlined), findsOneWidget);
    expect(find.byIcon(Icons.inventory_2_outlined), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
  });

  testWidgets('a large phone still shows icons, not a truncated word', (
    tester,
  ) async {
    const size = Size(412, 915);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _host(size: size, addMenuOpen: false, clientsCount: 5),
    );

    // 412 is below the measured width two worded pills need, so the words
    // are dropped outright. "St…" is not responsiveness.
    expect(find.text('Stock'), findsNothing);
    expect(find.byIcon(Icons.inventory_2_outlined), findsOneWidget);
  });

  testWidgets('keeps the labels once there is room for them', (tester) async {
    const size = Size(768, 1024);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _host(size: size, addMenuOpen: false, clientsCount: 5),
    );

    expect(find.text('Liste des clients'), findsOneWidget);
    expect(find.text('Stock'), findsOneWidget);
  });

  testWidgets('the add button stays a comfortable tap target everywhere', (
    tester,
  ) async {
    for (final size in _sizes.values) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _host(size: size, addMenuOpen: false, clientsCount: 0),
      );
      await tester.pumpAndSettle();

      final button = tester.getRect(find.byIcon(Icons.add));
      expect(
        button.width,
        greaterThanOrEqualTo(24.0),
        reason: 'the add icon must stay legible at $size',
      );

      final dial = tester.getRect(find.byType(AddClientSpeedDial));
      expect(
        dial.height,
        greaterThanOrEqualTo(48.0),
        reason: 'the add button must stay tappable at $size',
      );
    }
  });

  testWidgets('every kind can be chosen while the menu is open', (
    tester,
  ) async {
    const size = Size(360, 800);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final chosen = <ClientKind>[];

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: size),
        child: MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: MapBottomActionBar(
                  clientsLabel: 'Liste des clients',
                  clientsCount: 3,
                  onOpenClients: () {},
                  onOpenStock: () {},
                  addMenuOpen: true,
                  onToggleAddMenu: () {},
                  onSelectKind: chosen.add,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final kind in ClientKind.values) {
      await tester.tap(find.byIcon(ClientPalette.icon(kind)));
    }
    await tester.pump();

    expect(chosen.toSet(), ClientKind.values.toSet());
  });
}
