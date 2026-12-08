import 'package:echo_music/ui/shell/floating_nav_bar.dart';
import 'package:echo_music/ui/shell/nav_collapse.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ScrollMetrics _metrics({
  double pixels = 500,
  double max = 2000,
  AxisDirection direction = AxisDirection.down,
}) => FixedScrollMetrics(
  minScrollExtent: 0,
  maxScrollExtent: max,
  pixels: pixels,
  viewportDimension: 800,
  axisDirection: direction,
  devicePixelRatio: 3,
);

void main() {
  group('NavCollapseController', () {
    test('collapses once 20px have been scrolled down', () {
      final c = NavCollapseController();
      c.onScrollDelta(8);
      c.onScrollDelta(8);
      expect(c.isCollapsed, isFalse);
      c.onScrollDelta(4);
      expect(c.isCollapsed, isTrue);
    });

    test('expands once 20px have been scrolled back up', () {
      final c = NavCollapseController(collapsed: true);
      c.onScrollDelta(-15);
      expect(c.isCollapsed, isTrue);
      c.onScrollDelta(-5);
      expect(c.isCollapsed, isFalse);
    });

    test('a change of direction starts the count again', () {
      final c = NavCollapseController();
      c.onScrollDelta(15);
      c.onScrollDelta(-1);
      c.onScrollDelta(15);
      expect(c.isCollapsed, isFalse);
      c.onScrollDelta(5);
      expect(c.isCollapsed, isTrue);
    });

    test('the count restarts after each change of state', () {
      final c = NavCollapseController();
      c.onScrollDelta(30);
      expect(c.isCollapsed, isTrue);
      // Still scrolling down: nothing to do, and no credit carried over.
      c.onScrollDelta(100);
      c.onScrollDelta(-19);
      expect(c.isCollapsed, isTrue);
      c.onScrollDelta(-1);
      expect(c.isCollapsed, isFalse);
    });

    test('expand() brings the bar back and clears the count', () {
      final c = NavCollapseController();
      c.onScrollDelta(25);
      expect(c.isCollapsed, isTrue);
      c.expand();
      expect(c.isCollapsed, isFalse);
      c.onScrollDelta(19);
      expect(c.isCollapsed, isFalse);
    });

    test('notifies listeners only when the state changes', () {
      final c = NavCollapseController();
      var calls = 0;
      c.addListener(() => calls++);
      c.onScrollDelta(10);
      c.onScrollDelta(10);
      c.onScrollDelta(50);
      c.expand();
      c.expand();
      expect(calls, 2);
    });

    test('horizontal scrolling is ignored', () {
      final c = NavCollapseController();
      c.onScroll(_metrics(direction: AxisDirection.right), 100);
      expect(c.isCollapsed, isFalse);
      c.onScroll(_metrics(), 100);
      expect(c.isCollapsed, isTrue);
    });

    test('overscroll past either edge is ignored', () {
      final c = NavCollapseController();
      // A bouncing list springing back from above its top.
      c.onScroll(_metrics(pixels: -60), 30);
      expect(c.isCollapsed, isFalse);
      // Past the end.
      c.onScroll(_metrics(pixels: 2050), 30);
      expect(c.isCollapsed, isFalse);
    });
  });

  group('FloatingNavBar', () {
    Widget host(
      double progress, {
      VoidCallback? onExpand,
      ValueChanged<int>? onTap,
      int currentIndex = 2,
      bool reduceMotion = false,
    }) => MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: child!,
      ),
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            width: 360,
            height: 64,
            child: FloatingNavBar(
              currentIndex: currentIndex,
              onTap: onTap ?? (_) {},
              onSearch: () {},
              collapseProgress: progress,
              onExpand: onExpand,
            ),
          ),
        ),
      ),
    );

    testWidgets('expanded bar shows icons with accessible tab names', (
      tester,
    ) async {
      int? tapped;
      await tester.pumpWidget(host(0, onTap: (i) => tapped = i));
      for (final label in ['Home', 'Explore', 'Library']) {
        expect(find.text(label), findsNothing);
        expect(find.bySemanticsLabel(label), findsOneWidget);
      }
      expect(find.byIcon(Icons.library_music_rounded), findsOneWidget);
      await tester.tap(find.byIcon(Icons.home_outlined));
      expect(tapped, 0);
    });

    final selection = find.byKey(const ValueKey('nav-selection'));

    testWidgets('one capsule slides between selected tabs', (tester) async {
      await tester.pumpWidget(host(0, currentIndex: 0));
      final start = tester.getCenter(selection).dx;

      await tester.pumpWidget(host(0, currentIndex: 2));
      await tester.pump(const Duration(milliseconds: 80));
      final mid = tester.getCenter(selection).dx;
      await tester.pumpAndSettle();
      final end = tester.getCenter(selection).dx;

      expect(mid, greaterThan(start));
      expect(mid, lessThan(end));
      expect(find.byIcon(Icons.library_music_rounded), findsOneWidget);
    });

    testWidgets('dragging previews a tab and selects it on release', (
      tester,
    ) async {
      final selected = <int>[];
      await tester.pumpWidget(host(0, currentIndex: 0, onTap: selected.add));
      final start = tester.getCenter(selection);
      final destination = tester.getCenter(
        find.byIcon(Icons.library_music_outlined),
      );

      final gesture = await tester.startGesture(start);
      await gesture.moveBy(const Offset(30, 0));
      await gesture.moveTo(destination);
      await tester.pump();
      expect(tester.getCenter(selection).dx, closeTo(destination.dx, 1));
      expect(selected, isEmpty);

      await gesture.up();
      await tester.pumpAndSettle();
      expect(selected, [2]);
    });

    testWidgets('Reduce Motion moves the capsule immediately', (tester) async {
      await tester.pumpWidget(host(0, currentIndex: 0, reduceMotion: true));
      final destination = tester.getCenter(
        find.byIcon(Icons.library_music_outlined),
      );
      await tester.pumpWidget(host(0, currentIndex: 2, reduceMotion: true));
      expect(tester.getCenter(selection).dx, closeTo(destination.dx, 1));
    });

    testWidgets('collapsed bar is a circle with the active tab that expands', (
      tester,
    ) async {
      var expanded = 0;
      int? tapped;
      await tester.pumpWidget(
        host(1, onExpand: () => expanded++, onTap: (i) => tapped = i),
      );
      // Only the active tab's icon is left.
      expect(find.text('Library'), findsNothing);
      expect(find.byIcon(Icons.search_rounded), findsNothing);
      final circle = find.byIcon(Icons.library_music_rounded);
      expect(circle, findsOneWidget);
      expect(find.byType(InkWell), findsOneWidget);
      // The 64dp circle, inside its 1dp outline.
      expect(tester.getSize(find.byType(InkWell)), const Size(62, 62));
      await tester.tap(circle);
      expect(expanded, 1);
      expect(tapped, isNull);
      // A tap beside the circle (where the hidden tabs were) reaches nothing
      // in the bar.
      await tester.tapAt(tester.getCenter(find.byType(FloatingNavBar)));
      expect(expanded, 1);
      expect(tapped, isNull);
    });
  });
}
