import 'package:echo_music/core/theme.dart';
import 'package:echo_music/data/settings.dart';
import 'package:echo_music/ui/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Appearance saves the transparent theme switch and applies it', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final settings = await Settings.init();
    await tester.pumpWidget(
      ListenableBuilder(
        listenable: settings,
        builder: (context, _) => MaterialApp(
          theme: EchoTheme.build(
            brightness: Brightness.light,
            settings: settings,
          ),
          home: const AppearanceSettings(),
        ),
      ),
    );

    final title = find.text('Transparent Theme');
    final tile = find.ancestor(
      of: title,
      matching: find.byType(SwitchListTile),
    );
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);
    final before = Theme.of(tester.element(title)).cardTheme.color!.a;

    await tester.tap(title);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);
    expect(
      Theme.of(tester.element(title)).cardTheme.color!.a,
      lessThan(before),
    );
    expect(
      (await SharedPreferences.getInstance()).getBool('transparentTheme'),
      isTrue,
    );

    await tester.tap(title);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);
    expect(
      Theme.of(tester.element(title)).cardTheme.color!.a,
      closeTo(before, 0.001),
    );
  });
}
