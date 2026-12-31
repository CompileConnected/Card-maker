import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'package:cardmaker/inputs/card_inputs.dart';

const _fileChannel = MethodChannel('plugins.flutter.io/file_selector');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('pickCardFont', () {
    testWidgets('returns the bundled default selection', (tester) async {
      String? selected;
      await tester.pumpWidget(
        _host(
          () async => selected = await pickCardFont(
            tester.element(find.byType(Scaffold)),
            currentFamily: '',
          ),
        ),
      );
      await tester.tap(find.text('Choose font'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.tap(find.text('Roboto'));
      await tester.pumpAndSettle();
      expect(selected, '');
    });

    testWidgets(
      'keeps the current font visible while filtering and lists used fonts once',
      (tester) async {
        await tester.pumpWidget(
          _host(
            () async => pickCardFont(
              tester.element(find.byType(Scaffold)),
              currentFamily: 'Lato',
              usedFamilies: const ['Montserrat', 'Lato', 'Montserrat'],
            ),
          ),
        );
        await tester.tap(find.text('Choose font'));
        await tester.pumpAndSettle();
        expect(find.text('CURRENT FONT'), findsOneWidget);
        expect(find.text('USED ON THIS CARD'), findsOneWidget);
        expect(find.text('AVAILABLE FONTS'), findsOneWidget);
        expect(find.text('Lato'), findsOneWidget);
        expect(find.text('Montserrat'), findsWidgets);

        await tester.enterText(find.byType(TextField), 'mont');
        await tester.pumpAndSettle();
        expect(find.text('Lato'), findsOneWidget);
        expect(find.text('Montserrat'), findsOneWidget);
        expect(find.text('CURRENT FONT'), findsOneWidget);
        expect(find.text('USED ON THIS CARD'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'no-such-family');
        await tester.pumpAndSettle();
        expect(find.text('No fonts match that search.'), findsOneWidget);
      },
    );

    testWidgets(
      'default remains selectable and current is not repeated as available',
      (tester) async {
        String? selected;
        await tester.pumpWidget(
          _host(
            () async => selected = await pickCardFont(
              tester.element(find.byType(Scaffold)),
              currentFamily: 'Lato',
              usedFamilies: const ['', 'Lato'],
            ),
          ),
        );
        await tester.tap(find.text('Choose font'));
        await tester.pumpAndSettle();

        expect(find.text('Lato'), findsOneWidget);
        expect(find.text('Roboto'), findsOneWidget);
        await tester.tap(find.text('Roboto'));
        await tester.pumpAndSettle();
        expect(selected, '');
      },
    );

    testWidgets('fits a narrow screen while the keyboard is open', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(
        _host(
          () async => pickCardFont(
            tester.element(find.byType(Scaffold)),
            currentFamily: '',
          ),
        ),
      );
      await tester.tap(find.text('Choose font'));
      await tester.pumpAndSettle();
      expect(find.text('CURRENT FONT'), findsOneWidget);
      expect(find.text('Roboto'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('cancel returns null', (tester) async {
      String? selected = 'unchanged';
      await tester.pumpWidget(
        _host(
          () async => selected = await pickCardFont(
            tester.element(find.byType(Scaffold)),
          ),
        ),
      );
      await tester.tap(find.text('Choose font'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(selected, isNull);
    });

    testWidgets(
      'Google Fonts load failure keeps current font and re-enables picker',
      (tester) async {
        final allowRuntimeFetching = GoogleFonts.config.allowRuntimeFetching;
        GoogleFonts.config.allowRuntimeFetching = false;
        addTearDown(() {
          GoogleFonts.config.allowRuntimeFetching = allowRuntimeFetching;
        });
        var selected = 'Lato';
        await tester.pumpWidget(
          _host(
            () async => selected =
                await pickCardFont(
                  tester.element(find.byType(Scaffold)),
                  currentFamily: selected,
                  usedFamilies: const ['Montserrat'],
                ) ??
                selected,
          ),
        );
        await tester.tap(find.text('Choose font'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Montserrat'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Could not load this font. Your current font is unchanged.',
          ),
          findsOneWidget,
        );
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(Dialog), findsOneWidget);
        expect(selected, 'Lato');

        final defaultTile = find.ancestor(
          of: find.text('Roboto'),
          matching: find.byType(ListTile),
        );
        expect(tester.widget<ListTile>(defaultTile).enabled, isTrue);
      },
    );

    testWidgets(
      'closing while a font load is pending ignores late completion',
      (tester) async {
        final pending = Completer<void>();
        String? selected = 'unchanged';
        await tester.pumpWidget(
          _host(
            () async => selected = await pickCardFont(
              tester.element(find.byType(Scaffold)),
              currentFamily: 'Lato',
              usedFamilies: const ['Montserrat'],
              loadFont: (_) => pending.future,
            ),
          ),
        );
        await tester.tap(find.text('Choose font'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Montserrat'));
        await tester.pump();
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        pending.complete();
        await tester.pump();
        await tester.pump();
        expect(selected, isNull);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('pickCardImage', () {
    late Directory directory;
    setUp(
      () async =>
          directory = await Directory.systemTemp.createTemp('card-inputs-'),
    );
    tearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_fileChannel, null);
      await directory.delete(recursive: true);
    });

    test('returns a bounded provider for a valid PNG', () async {
      final file = File('${directory.path}/sample.png');
      await file.writeAsBytes(await _pngBytes());
      _select(file.path);
      final image = await pickCardImage();
      final resized = image!.provider;
      expect(image.aspect, 1);
      expect(resized.width, 2);
      expect(resized.height, 2);
    });

    test(
      'throws OversizedCardImageException for valid PNG over 8 MiB',
      () async {
        final validPng = await _pngBytes();
        final padded = Uint8List(_maxImageBytesForTest)..setAll(0, validPng);
        final file = File('${directory.path}/large.png');
        await file.writeAsBytes(padded);
        _select(file.path);
        await expectLater(
          pickCardImage(),
          throwsA(
            isA<OversizedCardImageException>().having(
              (e) => e.bytes.length,
              'bytes.length',
              _maxImageBytesForTest,
            ),
          ),
        );
      },
    );

    test('formatImageSize formats KB (1 KB minimum) and MB cleanly', () {
      expect(formatImageSize(512), '1 KB');
      expect(formatImageSize(2048), '2 KB');
      expect(formatImageSize(13 * 1024 * 1024), '13.0 MB');
    });

    test(
      'invalid or oversized headers fail safely before a valid retry',
      () async {
        final file = File('${directory.path}/photo.png');
        _select(file.path);
        final giant = await _pngBytes();
        ByteData.sublistView(giant).setUint32(16, 50000);
        for (final invalid in <List<int>>[
          [0xff, 0xd8, 0xff, 0xe1, 0xff, 0xff],
          [0xff, 0xd8, 0xff, 0xff],
          [0xff, 0xd8, 0xff, 0xc0, 0, 0],
          [137, 80, 78, 71],
          giant,
        ]) {
          await file.writeAsBytes(invalid);
          await expectLater(pickCardImage(), throwsFormatException);
        }
        await file.writeAsBytes(await _pngBytes());
        expect((await pickCardImage())?.provider, isA<ResizeImage>());
      },
    );

    test('cancellation returns null', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_fileChannel, (_) async => null);
      expect(await pickCardImage(), isNull);
    });

    test(
      'late picker cancellation leaves an existing image unchanged',
      () async {
        final file = File('${directory.path}/existing.png');
        await file.writeAsBytes(await _pngBytes());
        _select(file.path);
        var current = await pickCardImage();
        final existing = current;
        final pickerResult = Completer<Object?>();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(_fileChannel, (_) => pickerResult.future);

        final pendingImport = pickCardImage();
        pickerResult.complete(null);
        final replacement = await pendingImport;
        current = replacement ?? current;

        expect(replacement, isNull);
        expect(current, same(existing));
      },
    );

    test(
      'decodeCardImage rejects empty, invalid, and oversized bytes',
      () async {
        for (final bytes in <Uint8List>[
          Uint8List(0),
          Uint8List.fromList([1, 2, 3]),
          Uint8List(_maxImageBytesForTest),
        ]) {
          await expectLater(decodeCardImage(bytes), throwsFormatException);
        }
      },
    );
  });

  test(
    'phoneMotion reports unavailable and closes outside native platforms',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      var calls = 0;
      final done = expectLater(phoneMotion(() => calls++), emitsDone);
      await Future<void>.delayed(Duration.zero);
      await done;
      expect(calls, 1);
    },
  );

  test(
    'phoneMotion cancels and closes after one native sensor error',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      var unavailableCalls = 0;
      var cancelCalls = 0;
      final events = StreamController<UserAccelerometerEvent>(
        onCancel: () => cancelCalls++,
      );
      addTearDown(events.close);

      final motion = phoneMotion(
        () => unavailableCalls++,
        events: events.stream,
      );
      final completion = expectLater(motion, emitsDone);
      await Future<void>.delayed(Duration.zero);
      events.addError(StateError('sensor stream failed'));
      await completion;
      await Future<void>.delayed(Duration.zero);

      expect(unavailableCalls, 1);
      expect(cancelCalls, 1);
    },
  );
}

const _maxImageBytesForTest = 8 * 1024 * 1024 + 1;

Widget _host(Future<void> Function() onPressed) => MaterialApp(
  home: Scaffold(
    body: Builder(
      builder: (context) =>
          TextButton(onPressed: onPressed, child: const Text('Choose font')),
    ),
  ),
);

void _select(String path) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_fileChannel, (_) async => [path]);
}

Future<Uint8List> _pngBytes() async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    const ui.Rect.fromLTWH(0, 0, 2, 2),
    ui.Paint()..color = const ui.Color(0xffff0000),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(2, 2);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}
