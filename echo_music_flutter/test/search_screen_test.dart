import 'dart:async';

import 'package:echo_music/core/theme.dart';
import 'package:echo_music/data/settings.dart';
import 'package:echo_music/innertube/models/yt_item.dart';
import 'package:echo_music/innertube/pages/pages.dart';
import 'package:echo_music/innertube/youtube.dart';
import 'package:echo_music/ui/screens/search_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SearchApi implements YouTube {
  final summary = Completer<SearchSummaryPage>();

  @override
  Future<SearchSummaryPage> searchSummary(String query) => summary.future;

  @override
  Future<SearchResult> search(String query, String filter) async =>
      const SearchResult(
        items: [ArtistItem(id: 'filtered', title: 'Filtered')],
      );

  @override
  Future<SearchSuggestions> searchSuggestions(String query) async =>
      const SearchSuggestions(
        queries: [],
        recommendedItems: [ArtistItem(id: 'suggested', title: 'Suggested')],
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _summary = SearchSummaryPage([
  SearchSummary(
    title: 'Top results',
    items: [ArtistItem(id: 'result', title: 'Result')],
  ),
]);

void main() {
  Future<void> openSearch(WidgetTester tester, _SearchApi api) async {
    SharedPreferences.setMockInitialValues({
      'transparentTheme': true,
      'pauseSearchHistory': true,
    });
    final settings = await Settings.init();
    await tester.pumpWidget(
      MaterialApp(
        theme: EchoTheme.build(
          brightness: Brightness.light,
          settings: settings,
        ),
        home: SearchScreen(initialQuery: 'Music', youtube: api),
      ),
    );
    await tester.pump();
  }

  testWidgets('editing hides results until suggestions close', (tester) async {
    final api = _SearchApi();
    await openSearch(tester, api);
    api.summary.complete(_summary);
    await tester.pumpAndSettle();
    expect(find.text('Result').hitTestable(), findsOneWidget);

    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(find.text('Suggested').hitTestable(), findsOneWidget);
    expect(find.text('Result').hitTestable(), findsNothing);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Result').hitTestable(), findsOneWidget);
    expect(find.text('Suggested').hitTestable(), findsNothing);
  });

  testWidgets('a slower summary cannot replace filtered results', (
    tester,
  ) async {
    final api = _SearchApi();
    await openSearch(tester, api);
    await tester.tap(find.text('Artists'));
    await tester.pumpAndSettle();
    expect(find.text('Filtered'), findsOneWidget);

    api.summary.complete(_summary);
    await tester.pumpAndSettle();
    expect(find.text('Filtered'), findsOneWidget);
    expect(find.text('Result'), findsNothing);
  });
}
