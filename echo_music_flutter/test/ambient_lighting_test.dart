import 'dart:ui' as ui;

import 'package:echo_music/playback/audio_handler.dart';
import 'package:echo_music/playback/media_metadata.dart';
import 'package:echo_music/ui/player/ambient_lighting.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';

class _TestPlayer implements AudioPlayer {
  @override
  PlayerState get playerState => PlayerState(true, ProcessingState.ready);

  @override
  Stream<PlayerState> get playerStateStream => Stream.value(playerState);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TestHandler implements EchoAudioHandler {
  @override
  final player = _TestPlayer();

  @override
  final currentMetadata = ValueNotifier<MediaMetadata?>(
    const MediaMetadata(id: 'test', title: 'Test track', artists: []),
  );

  @override
  final isLoadingItem = ValueNotifier(false);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('the light is visible at the edges without native beat data', (
    tester,
  ) async {
    final handler = _TestHandler();
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: AmbientLightingScope(
          enabled: true,
          handler: handler,
          child: const Center(
            child: SizedBox(
              width: 390,
              height: 620,
              child: AmbientLightBackdrop(),
            ),
          ),
        ),
      ),
    );
    for (var frame = 0; frame < 12; frame++) {
      await tester.pump(const Duration(milliseconds: 80));
    }

    final finder = find.descendant(
      of: find.byType(AmbientLightBackdrop),
      matching: find.byType(CustomPaint),
    );
    final painter = tester.widget<CustomPaint>(finder).painter!;
    final pixels = (await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      painter.paint(ui.Canvas(recorder), const Size(390, 620));
      final picture = recorder.endRecording();
      final image = await picture.toImage(390, 620);
      final bytes = await image.toByteData();
      image.dispose();
      picture.dispose();
      return bytes;
    }))!;
    int alpha(int x, int y) => pixels.getUint8((390 * y + x) * 4 + 3);
    expect(alpha(3, 235), greaterThan(55));
    expect(alpha(195, 310), isZero);

    await tester.pumpWidget(const SizedBox());
    handler.currentMetadata.dispose();
    handler.isLoadingItem.dispose();
  });
}
