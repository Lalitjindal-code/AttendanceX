import 'dart:async';
import '../../../core/widgets/account_widgets.dart';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr/qr.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/enums/day_of_week.dart';
import '../../../database/database_providers.dart';
import '../../../services/widget_service.dart';
import '../../settings/providers/semester_provider.dart';
import '../../settings/providers/settings_provider.dart';
import '../../subjects/providers/subject_providers.dart';
import '../providers/schedule_providers.dart';
import '../services/timetable_qr.dart';

class TimetableQrScreen extends ConsumerStatefulWidget {
  const TimetableQrScreen({super.key});
  @override
  ConsumerState<TimetableQrScreen> createState() => _TimetableQrScreenState();
}

class _TimetableQrScreenState extends ConsumerState<TimetableQrScreen> {
  bool _busy = false;

  Future<void> _import(bool gallery) async {
    if (_busy) return;
    final semester = ref.read(semesterStateProvider);
    if (semester == null) return;
    final db = ref.read(isarProvider);
    setState(() => _busy = true);
    try {
      String? raw;
      if (gallery) {
        final image = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          requestFullMetadata: false,
        );
        if (image == null || !mounted) return;
        final scanner = MobileScannerController(autoStart: false);
        try {
          final capture = await scanner.analyzeImage(
            image.path,
            formats: const [BarcodeFormat.qrCode],
          );
          if (capture != null) raw = _payload(capture);
        } finally {
          await scanner.dispose();
        }
        if (raw == null) {
          throw const FormatException(
            'No Attendify QR found. Select a clear, uncropped QR image.',
          );
        }
      } else {
        raw = await Navigator.of(
          context,
        ).push<String>(MaterialPageRoute(builder: (_) => const _Camera()));
      }
      if (raw == null || !mounted) return;
      if (ref.read(semesterStateProvider)?.id != semester.id) {
        throw StateError('Semester changed.');
      }
      final page = TimetableQr.decodePage(raw);
      if (page.pages > 1) {
        // One scanned page of a multi-page set is a partial timetable:
        // never import it silently as if it were complete.
        final proceed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Partial timetable'),
            content: Text(
              'This is page ${page.page} of ${page.pages}. '
              'Importing it adds only the classes on this page. '
              'Scan every page to import the full timetable.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Import this page'),
              ),
            ],
          ),
        );
        if (proceed != true || !mounted) return;
        if (ref.read(semesterStateProvider)?.id != semester.id) {
          throw StateError('Semester changed.');
        }
      }
      final preview = TimetablePreview.load(db, semester.id, page.rows);
      final result = await Navigator.of(context).push<int>(
        MaterialPageRoute(
          builder: (_) => _Preview(preview: preview, semester: semester.name),
        ),
      );
      if (result != null && mounted) Navigator.of(context).pop(result);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is FormatException
                  ? error.message
                  : 'Unable to read the QR. Check permissions and try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final semester = ref.watch(semesterStateProvider);
    final subjects = ref.watch(subjectsProvider);
    final schedules = ref.watch(allSchedulesProvider);
    final mobile =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final theme = Theme.of(context);
    Widget share;
    if (semester == null) {
      share = const Text('Choose a semester first.');
    } else if (subjects.hasError || schedules.hasError) {
      share = const Text('Unable to load your timetable.');
    } else if (!subjects.hasValue || !schedules.hasValue) {
      share = const LinearProgressIndicator();
    } else {
      try {
        final exported = TimetableQr.exportResult(
          subjects.requireValue,
          schedules.requireValue,
          semester.id,
        );
        final rows = exported.rows;
        final pages = TimetableQr.pages(rows);
        share = pages.isEmpty
            ? const Text('Add a class or import a QR to start sharing.')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (exported.skipped > 0)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        '${exported.skipped} class(es) skipped: check subject names, rooms and times.',
                      ),
                    ),
                  if (pages.length > 1)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        'This timetable has ${pages.length} QR pages. Share and scan every page.',
                      ),
                    ),
                  _Codes(
                    key: ValueKey(pages.join('|')),
                    pages: pages,
                    total: rows.length,
                  ),
                ],
              );
      } on FormatException {
        share = const Text(
          'Check subject names, rooms and class times before sharing.',
        );
      }
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Timetable QR')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                AccountBanner(
                  scene: CardScene.orbit,
                  label: 'Timetable QR',
                  title: 'Import classes',
                  leading: const Icon(
                    Icons.qr_code_rounded,
                    color: Colors.white,
                  ),
                  detail: semester == null
                      ? 'Select an active semester in Settings.'
                      : 'Review additions to ${semester.name} before saving. Your existing classes stay in place.',
                ),
                const SizedBox(height: 14),
                if (mobile)
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _busy || semester == null
                            ? null
                            : () => _import(false),
                        icon: const Icon(Icons.qr_code_scanner),
                        label: const Text('Scan QR'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy || semester == null
                            ? null
                            : () => _import(true),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('From gallery'),
                      ),
                    ],
                  )
                else
                  const Text('Open Attendify on Android or iOS to scan a QR.'),
                if (_busy) const LinearProgressIndicator(),
                const Divider(height: 36),
                Text('Share my timetable', style: theme.textTheme.titleLarge),
                const SizedBox(height: 6),
                const Text(
                  'Anyone with this QR can see subject names, days, times, class types and rooms. Attendance and profile details stay private.',
                ),
                const SizedBox(height: 16),
                share,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String? _payload(BarcodeCapture capture) {
  for (final code in capture.barcodes) {
    final text = code.rawValue;
    if (code.format == BarcodeFormat.qrCode &&
        text != null &&
        text.startsWith(TimetableQr.prefix)) {
      return text;
    }
  }
  return null;
}

class _Camera extends StatefulWidget {
  const _Camera();
  @override
  State<_Camera> createState() => _CameraState();
}

class _CameraState extends State<_Camera> {
  bool _finished = false;
  bool _invalid = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Scan timetable')),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: MobileScanner(
              errorBuilder: (context, error) => const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Camera unavailable. Allow camera access in Settings or go back and choose From gallery.',
                  ),
                ),
              ),
              onDetect: (capture) {
                if (!mounted ||
                    _finished ||
                    ModalRoute.of(context)?.isCurrent != true) {
                  return;
                }
                final text = _payload(capture);
                if (text == null) {
                  if (!_invalid) setState(() => _invalid = true);
                  return;
                }
                _finished = true;
                Navigator.pop(context, text);
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Text(
              _invalid
                  ? 'Use a timetable QR generated by Attendify.'
                  : 'Keep the entire QR in view. You can review classes before saving.',
            ),
          ),
        ],
      ),
    ),
  );
}

class _Codes extends StatefulWidget {
  final List<String> pages;
  final int total;
  const _Codes({required super.key, required this.pages, required this.total});
  @override
  State<_Codes> createState() => _CodesState();
}

class _CodesState extends State<_Codes> {
  int _index = 0;
  bool _sharing = false;
  late final images = widget.pages
      .map(
        (text) => QrImage(
          QrCode.fromData(data: text, errorCorrectLevel: QrErrorCorrectLevel.M),
        ),
      )
      .toList();

  Future<void> _share() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    final box = context.findRenderObject() as RenderBox;
    final origin = box.localToGlobal(Offset.zero) & box.size;
    try {
      final files = <XFile>[];
      final names = <String>[];
      for (var i = 0; i < images.length; i++) {
        final bytes = await TimetablePainter(images[i]).png();
        final name = 'Attendify-timetable-${i + 1}.png';
        files.add(XFile.fromData(bytes, mimeType: 'image/png', name: name));
        names.add(name);
      }
      if (mounted) {
        await Share.shareXFiles(
          files,
          fileNameOverrides: names,
          sharePositionOrigin: origin,
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not share. Try scanning the displayed QR.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final single = images.length == 1;
    return Column(
      children: [
        Text(
          '${widget.total} weekly classes',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (!single) ...[
          const Text('Scan each part separately to import the full week.'),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Previous QR',
                onPressed: _index == 0 ? null : () => setState(() => _index--),
                icon: const Icon(Icons.chevron_left),
              ),
              Text('Part ${_index + 1} of ${images.length}'),
              IconButton(
                tooltip: 'Next QR',
                onPressed: _index == images.length - 1
                    ? null
                    : () => setState(() => _index++),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: AspectRatio(
            aspectRatio: 1,
            child: Semantics(
              label: 'Timetable QR, part ${_index + 1}',
              image: true,
              child: CustomPaint(painter: TimetablePainter(images[_index])),
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _sharing ? null : _share,
          icon: const Icon(Icons.share_outlined),
          label: Text(single ? 'Share QR image' : 'Share all QR images'),
        ),
      ],
    );
  }
}

class TimetablePainter extends CustomPainter {
  final QrImage image;
  TimetablePainter(this.image);
  @override
  void paint(Canvas canvas, Size size) {
    final n = image.moduleCount;
    final unit = size.shortestSide / (n + 8);
    final ink = Paint()
      ..isAntiAlias = false
      ..color = Colors.white;
    canvas.drawRect(Offset.zero & size, ink);
    ink.color = Colors.black;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (image.isDark(y, x)) {
          canvas.drawRect(
            Rect.fromLTRB(
              (x + 4) * unit,
              (y + 4) * unit,
              (x + 5) * unit,
              (y + 5) * unit,
            ),
            ink,
          );
        }
      }
    }
  }

  Future<Uint8List> png() async {
    final side = (image.moduleCount + 8) * 12;
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder), Size.square(side.toDouble()));
    final picture = recorder.endRecording();
    try {
      final rendered = await picture.toImage(side, side);
      try {
        final bytes = await rendered.toByteData(format: ui.ImageByteFormat.png);
        return bytes!.buffer.asUint8List(
          bytes.offsetInBytes,
          bytes.lengthInBytes,
        );
      } finally {
        rendered.dispose();
      }
    } finally {
      picture.dispose();
    }
  }

  @override
  bool shouldRepaint(TimetablePainter oldDelegate) =>
      oldDelegate.image != image;
}

class _Preview extends ConsumerStatefulWidget {
  final TimetablePreview preview;
  final String semester;
  const _Preview({required this.preview, required this.semester});
  @override
  ConsumerState<_Preview> createState() => _PreviewState();
}

class _PreviewState extends ConsumerState<_Preview> {
  bool _saving = false;
  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final db = ref.read(isarProvider);
      final added = await widget.preview.save(
        db,
        goal: ref.read(settingsProvider).defaultGoalPercentage,
        stillActive: () =>
            mounted &&
            ref.read(semesterStateProvider)?.id == widget.preview.semesterId &&
            identical(ref.read(isarProvider), db),
      );
      if (mounted) {
        unawaited(WidgetService.instance.updateWidget());
        Navigator.pop(context, added);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Nothing imported. Check your semester and scan again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.preview;
    final skipped = preview.items.length - preview.added;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('Review classes')),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: _saving || preview.added == 0 ? null : _save,
              child: Text(
                preview.added == 0
                    ? 'Nothing to add'
                    : 'Import ${preview.added} classes',
              ),
            ),
          ),
        ),
        body: ListView.builder(
          itemCount: preview.items.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  '${widget.semester} · ${preview.newSubjects.length} new subjects · $skipped skipped',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              );
            }
            final item = preview.items[index - 1];
            final row = item.slot;
            final label = switch (item.decision) {
              SlotDecision.add => 'Add',
              SlotDecision.duplicate => 'Already saved',
              SlotDecision.conflict => 'Time conflict',
              SlotDecision.archived => 'Archived subject',
            };
            return ListTile(
              leading: Text(DayOfWeek.fromInt(row.day).shortLabel),
              title: Text(row.name),
              subtitle: Text(
                '${row.start}–${row.end} · ${row.type.name}${row.room.isEmpty ? '' : ' · ${row.room}'}\n$label',
              ),
              isThreeLine: true,
              trailing: Icon(
                item.decision == SlotDecision.add
                    ? Icons.add_circle_outline
                    : Icons.remove_circle_outline,
                color: item.decision == SlotDecision.add
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outline,
              ),
            );
          },
        ),
      ),
    );
  }
}
