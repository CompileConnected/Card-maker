import 'dart:typed_data';

import 'package:card_core/card_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cardmaker/export/contact_export.dart';
import 'package:cardmaker/preview/qr_layer_view.dart';

final _contact = BusinessCard(
  id: 'contact-1',
  name: 'Ada\\;Lovelace, PhD\nSecond line',
  role: 'Engineer; Research,\nLead',
  email: 'ada@example.com',
);

Widget _host({
  required ValueChanged<Future<ContactExportResult?>> onOpen,
  bool hasUnsavedChanges = false,
  Future<void> Function(String text)? copyText,
  Future<bool> Function({
    required String filename,
    required String contents,
    required String mimeType,
  })?
  downloadFile,
  Future<bool> Function({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  })?
  downloadBinary,
  Future<Uint8List> Function(String payload)? renderQrPng,
  bool? supportsDownload,
  TextScaler textScaler = TextScaler.noScaling,
}) => MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: textScaler),
    child: child!,
  ),
  home: Scaffold(
    body: Builder(
      builder: (context) => Center(
        child: TextButton(
          onPressed: () => onOpen(
            showContactExportDialog(
              context,
              contact: _contact,
              hasUnsavedChanges: hasUnsavedChanges,
              copyText: copyText,
              downloadFile: downloadFile,
              downloadBinary: downloadBinary,
              renderQrPng: renderQrPng,
              supportsDownload: supportsDownload,
            ),
          ),
          child: const Text('Open export'),
        ),
      ),
    ),
  ),
);

Future<Future<ContactExportResult?>> _open(WidgetTester tester) async {
  late Future<ContactExportResult?> result;
  await tester.tap(find.text('Open export'));
  // The host stores the future as the dialog opens.
  result = _openedResult!;
  _openedResult = null;
  await tester.pumpAndSettle();
  return result;
}

Future<ContactExportResult?>? _openedResult;

Widget _testHost({
  bool hasUnsavedChanges = false,
  Future<void> Function(String text)? copyText,
  Future<bool> Function({
    required String filename,
    required String contents,
    required String mimeType,
  })?
  downloadFile,
  Future<bool> Function({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  })?
  downloadBinary,
  Future<Uint8List> Function(String payload)? renderQrPng,
  bool? supportsDownload,
  TextScaler textScaler = TextScaler.noScaling,
}) => _host(
  onOpen: (future) => _openedResult = future,
  hasUnsavedChanges: hasUnsavedChanges,
  copyText: copyText,
  downloadFile: downloadFile,
  downloadBinary: downloadBinary,
  renderQrPng: renderQrPng,
  supportsDownload: supportsDownload,
  textScaler: textScaler,
);

void main() {
  setUp(() => _openedResult = null);

  testWidgets('shows default vCard details, filename, and escaped preview', (
    tester,
  ) async {
    await tester.pumpWidget(_testHost());
    await _open(tester);

    expect(find.text('vCard (.vcf)'), findsOneWidget);
    expect(find.text(_contact.name), findsOneWidget);
    expect(find.text(_contact.role), findsOneWidget);
    expect(find.text(_contact.email), findsOneWidget);
    expect(
      find.text('Filename: ada-;lovelace,-phd-second-line.vcf'),
      findsOneWidget,
    );
    expect(find.text(encodeVCard(_contact)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('switching format updates preview and filename', (tester) async {
    await tester.pumpWidget(_testHost());
    await _open(tester);
    await tester.tap(find.text('JSON (v1)'));
    await tester.pumpAndSettle();

    expect(find.text(encodeBusinessCard(_contact)), findsOneWidget);
    expect(
      find.text('Filename: ada-;lovelace,-phd-second-line.json'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('unsaved changes notice is conditional', (tester) async {
    await tester.pumpWidget(_testHost());
    await _open(tester);
    expect(
      find.textContaining('Exports the saved contact details.'),
      findsNothing,
    );
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(_testHost(hasUnsavedChanges: true));
    await _open(tester);
    expect(
      find.text(
        'Exports the saved contact details. Apply changes to include recent edits.',
      ),
      findsOneWidget,
    );
  });

  for (final closeAction in ['Cancel', 'Close']) {
    testWidgets('$closeAction closes without invoking export adapters', (
      tester,
    ) async {
      var copies = 0;
      var downloads = 0;
      await tester.pumpWidget(
        _testHost(
          copyText: (_) async => copies++,
          downloadFile:
              ({
                required filename,
                required contents,
                required mimeType,
              }) async {
                downloads++;
                return true;
              },
          supportsDownload: true,
        ),
      );
      final result = await _open(tester);
      await tester.tap(
        closeAction == 'Cancel' ? find.text('Cancel') : find.byTooltip('Close'),
      );
      await tester.pumpAndSettle();

      expect(await result, isNull);
      expect(copies, 0);
      expect(downloads, 0);
    });
  }

  testWidgets('Copy returns the exact vCard result', (tester) async {
    String? copied;
    await tester.pumpWidget(_testHost(copyText: (text) async => copied = text));
    final result = await _open(tester);
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();

    expect(copied, encodeVCard(_contact));
    expect(await result, (
      format: ContactExportFormat.vcard,
      outcome: ContactExportOutcome.copied,
      filename: 'ada-;lovelace,-phd-second-line.vcf',
    ));
  });

  testWidgets('Copy returns the exact JSON result after format switch', (
    tester,
  ) async {
    String? copied;
    await tester.pumpWidget(_testHost(copyText: (text) async => copied = text));
    final result = await _open(tester);
    await tester.tap(find.text('JSON (v1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();

    expect(copied, encodeBusinessCard(_contact));
    expect(await result, (
      format: ContactExportFormat.json,
      outcome: ContactExportOutcome.copied,
      filename: 'ada-;lovelace,-phd-second-line.json',
    ));
  });

  testWidgets('Download receives exact data and returns downloaded result', (
    tester,
  ) async {
    Map<String, String>? call;
    await tester.pumpWidget(
      _testHost(
        supportsDownload: true,
        downloadFile:
            ({required filename, required contents, required mimeType}) async {
              call = {
                'filename': filename,
                'contents': contents,
                'mimeType': mimeType,
              };
              return true;
            },
      ),
    );
    final result = await _open(tester);
    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();

    expect(call, {
      'filename': 'ada-;lovelace,-phd-second-line.vcf',
      'contents': encodeVCard(_contact),
      'mimeType': 'text/vcard;charset=utf-8',
    });
    expect(await result, (
      format: ContactExportFormat.vcard,
      outcome: ContactExportOutcome.downloaded,
      filename: 'ada-;lovelace,-phd-second-line.vcf',
    ));
  });

  testWidgets('copy error stays open and retry succeeds', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(
      _testHost(
        copyText: (_) async {
          if (attempts++ == 0) throw StateError('clipboard failed');
        },
      ),
    );
    final result = await _open(tester);
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(
      find.text('Could not export this contact. Try again.'),
      findsOneWidget,
    );
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Export contact'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    expect(
      find.text('Could not export this contact. Try again.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect((await result)?.outcome, ContactExportOutcome.copied);
    expect(attempts, 2);
  });

  testWidgets('download false stays open and retry succeeds', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(
      _testHost(
        supportsDownload: true,
        downloadFile: ({
          required filename,
          required contents,
          required mimeType,
        }) async => attempts++ > 0,
      ),
    );
    final result = await _open(tester);
    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();
    expect(
      find.text('Could not export this contact. Try again.'),
      findsOneWidget,
    );
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Export contact'), findsOneWidget);
    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();
    expect((await result)?.outcome, ContactExportOutcome.downloaded);
    expect(attempts, 2);
  });

  for (final format in ContactExportFormat.values) {
    testWidgets('fits narrow viewport at large text scale (${format.name})', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _testHost(
          hasUnsavedChanges: true,
          supportsDownload: true,
          textScaler: const TextScaler.linear(1.8),
        ),
      );
      await _open(tester);
      if (format == ContactExportFormat.json) {
        await tester.drag(
          find.byType(SingleChildScrollView).first,
          const Offset(0, -240),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('JSON'));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Copy'), findsOneWidget);
      expect(find.text('Download'), findsOneWidget);
    });
  }

  testWidgets('QR PNG tab previews and downloads just the QR code image', (
    tester,
  ) async {
    String? renderedPayload;
    String? downloadedFilename;
    String? downloadedMime;
    Uint8List? downloadedBytes;
    final fakePng = Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a]);
    await tester.pumpWidget(
      _testHost(
        supportsDownload: true,
        renderQrPng: (payload) async {
          renderedPayload = payload;
          return fakePng;
        },
        downloadBinary:
            ({required filename, required bytes, required mimeType}) async {
              downloadedFilename = filename;
              downloadedBytes = bytes;
              downloadedMime = mimeType;
              return true;
            },
      ),
    );
    final result = await _open(tester);
    await tester.tap(find.text('QR PNG'));
    await tester.pumpAndSettle();

    expect(find.byType(QrLayerView), findsOneWidget);
    expect(
      find.text('Filename: ada-;lovelace,-phd-second-line-qr.png'),
      findsOneWidget,
    );
    await tester.tap(find.text('Download PNG'));
    await tester.pumpAndSettle();

    expect(renderedPayload, encodeVCard(_contact));
    expect(downloadedFilename, 'ada-;lovelace,-phd-second-line-qr.png');
    expect(downloadedMime, 'image/png');
    expect(downloadedBytes, fakePng);
    expect((await result)?.outcome, ContactExportOutcome.downloaded);
    expect((await result)?.filename, 'ada-;lovelace,-phd-second-line-qr.png');
  });

  testWidgets('renderQrPngBytes outputs a valid PNG header', (tester) async {
    final bytes = await tester.runAsync(
      () => QrLayerView.renderQrPngBytes(encodeVCard(_contact), size: 256),
    );
    expect(bytes, isNotNull);
    expect(bytes!.take(4).toList(), [0x89, 0x50, 0x4e, 0x47]);
    expect(bytes.length, greaterThan(100));
  });
}
