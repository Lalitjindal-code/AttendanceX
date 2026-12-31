import 'dart:convert';
import 'dart:io';
import 'package:isar_community/isar.dart';
import '../../../core/enums/lecture_type.dart';
import '../../../database/collections/schedule_collection.dart';
import '../../../database/collections/semester_collection.dart';
import '../../../database/collections/subject_collection.dart';
import '../../../engines/subject_validator.dart';

String _key(String name) => SubjectValidator.normalizeName(name).toLowerCase();
final _time = RegExp(r'^(?:[01][0-9]|2[0-3]):[0-5][0-9]$');
final _unsafe = RegExp(r'[\x00-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]');

class SharedClass {
  final String name, start, end, room;
  final LectureType type;
  final int day;
  const SharedClass(
    this.name,
    this.day,
    this.start,
    this.end,
    this.type,
    this.room,
  );

  List<Object> get fields => [name, day, start, end, type.name, room];

  static SharedClass parse(Object? row) {
    if (row case [
      final String name,
      final int day,
      final String start,
      final String end,
      final String kind,
      final String room,
    ]) {
      if (day >= 1 &&
          day <= 7 &&
          _time.hasMatch(start) &&
          _time.hasMatch(end) &&
          start.compareTo(end) < 0 &&
          name.length <= 60 &&
          SubjectValidator.validateName(name) == null &&
          room.length <= 80 &&
          !_unsafe.hasMatch(name + room)) {
        for (final type in LectureType.values) {
          if (type.name == kind) {
            return SharedClass(
              SubjectValidator.normalizeName(name),
              day,
              start,
              end,
              type,
              room.trim(),
            );
          }
        }
      }
    }
    throw const FormatException('Invalid class details in timetable.');
  }
}

class _LimitedOutput implements Sink<List<int>> {
  final bytes = <int>[];
  @override
  void add(List<int> data) {
    if (data.length + bytes.length > 65536) {
      throw const FormatException('Timetable too large.');
    }
    bytes.addAll(data);
  }

  @override
  void close() {}
}

/// A page is self-contained. No links, network lookups or database IDs.
class TimetableQr {
  static const prefix = 'ATTENDIFY:TT1:';
  static const maxLength = 1100;
  static const maxRows = 80;

  static ({List<SharedClass> rows, int skipped}) exportResult(
    List<Subject> subjects,
    List<Schedule> slots,
    int semesterId,
  ) {
    final names = {
      for (final s in subjects)
        if (s.isActive && s.semesterId == semesterId) s.id: s.name,
    };
    final rows = <SharedClass>[];
    var skipped = 0;
    for (final slot in slots) {
      final name = names[slot.subjectId];
      if (slot.semesterId != semesterId || name == null) continue;
      try {
        rows.add(
          SharedClass.parse([
            name,
            slot.dayOfWeek,
            slot.startTime,
            slot.endTime,
            slot.type.name,
            slot.room ?? '',
          ]),
        );
      } on FormatException {
        // One legacy invalid row must not block sharing the rest.
        skipped++;
      }
    }
    rows.sort(
      (a, b) =>
          a.day != b.day ? a.day.compareTo(b.day) : a.start.compareTo(b.start),
    );
    return (rows: rows, skipped: skipped);
  }

  static List<SharedClass> exportRows(
    List<Subject> subjects,
    List<Schedule> slots,
    int semesterId,
  ) => exportResult(subjects, slots, semesterId).rows;

  static List<String> pages(List<SharedClass> rows) {
    if (rows.isEmpty) return [];
    final chunks = _chunks(rows);
    final setId = _setId(rows);
    return [
      for (var i = 0; i < chunks.length; i++)
        prefix +
            base64Url.encode(
              zlib.encode(
                utf8.encode(
                  jsonEncode({
                    'v': 2,
                    'set': setId,
                    'page': i + 1,
                    'pages': chunks.length,
                    'rows': chunks[i].map((row) => row.fields).toList(),
                  }),
                ),
              ),
            ),
    ];
  }

  static String _setId(List<SharedClass> rows) {
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode(
      jsonEncode(rows.map((r) => r.fields).toList()),
    )) {
      hash ^= byte;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  static List<List<SharedClass>> _chunks(List<SharedClass> rows) {
    bool fits(List<SharedClass> chunk) {
      if (chunk.length > maxRows) return false;
      // Reserve room for v2 metadata.
      final json = jsonEncode({
        'v': 2,
        'set': '00000000',
        'page': 99,
        'pages': 99,
        'rows': chunk.map((row) => row.fields).toList(),
      });
      return prefix.length +
              base64Url.encode(zlib.encode(utf8.encode(json))).length <=
          maxLength;
    }

    if (fits(rows)) return [rows];
    if (rows.length == 1) {
      throw const FormatException('Class details too long.');
    }
    final mid = rows.length ~/ 2;
    return [..._chunks(rows.sublist(0, mid)), ..._chunks(rows.sublist(mid))];
  }

  static ({List<SharedClass> rows, String? setId, int page, int pages})
  decodePage(String raw) {
    if (!raw.startsWith(prefix) || raw.length > maxLength) {
      throw const FormatException('Choose an Attendify timetable QR.');
    }
    try {
      final sink = _LimitedOutput();
      final decoder = zlib.decoder.startChunkedConversion(sink);
      decoder.add(base64Url.decode(raw.substring(prefix.length)));
      decoder.close();
      final value = jsonDecode(utf8.decode(sink.bytes));
      if (value is List) {
        // Legacy v1 page: no identity/completeness metadata.
        if (value.isEmpty || value.length > maxRows) {
          throw const FormatException();
        }
        return (
          rows: List.unmodifiable(value.map(SharedClass.parse)),
          setId: null,
          page: 1,
          pages: 1,
        );
      }
      if (value is Map<String, dynamic> && value['v'] == 2) {
        final rows = value['rows'];
        final page = value['page'];
        final pages = value['pages'];
        final setId = value['set'];
        if (rows is! List ||
            rows.isEmpty ||
            rows.length > maxRows ||
            page is! int ||
            pages is! int ||
            page < 1 ||
            pages < page ||
            pages > 100 ||
            setId is! String ||
            !RegExp(r'^[a-f0-9]{8}$').hasMatch(setId)) {
          throw const FormatException();
        }
        return (
          rows: List.unmodifiable(rows.map(SharedClass.parse)),
          setId: setId,
          page: page,
          pages: pages,
        );
      }
      throw const FormatException();
    } catch (_) {
      throw const FormatException('Unreadable timetable. Ask for a new QR.');
    }
  }

  static List<SharedClass> decode(String raw) => decodePage(raw).rows;
}

enum SlotDecision { add, duplicate, conflict, archived }

typedef PreviewItem = ({SharedClass slot, SlotDecision decision});

class TimetablePreview {
  final int semesterId;
  final List<PreviewItem> items;
  final Set<String> newSubjects;
  TimetablePreview._(this.semesterId, this.items, this.newSubjects);
  int get added => items.where((i) => i.decision == SlotDecision.add).length;

  factory TimetablePreview.plan(
    int semesterId,
    List<SharedClass> rows,
    List<Subject> subjects,
    List<Schedule> slots,
  ) {
    final byName = {
      for (final s in subjects)
        if (s.semesterId == semesterId) _key(s.name): s,
    };
    final byId = {
      for (final s in subjects)
        if (s.semesterId == semesterId) s.id: s.name,
    };
    final occupied = [
      for (final slot in slots)
        if (slot.semesterId == semesterId)
          SharedClass(
            byId[slot.subjectId] ?? '',
            slot.dayOfWeek,
            slot.startTime,
            slot.endTime,
            slot.type,
            slot.room ?? '',
          ),
    ];
    final items = <PreviewItem>[];
    final newSubjects = <String>{};
    for (final row in rows) {
      final key = _key(row.name);
      var decision = SlotDecision.add;
      if (byName[key]?.isActive == false) {
        decision = SlotDecision.archived;
      } else {
        for (final old in occupied) {
          if (old.day != row.day ||
              old.start.compareTo(row.end) >= 0 ||
              old.end.compareTo(row.start) <= 0) {
            continue;
          }
          decision =
              old.start == row.start &&
                  old.end == row.end &&
                  _key(old.name) == key &&
                  old.type == row.type &&
                  old.room.trim() == row.room
              ? SlotDecision.duplicate
              : SlotDecision.conflict;
          break;
        }
      }
      if (decision == SlotDecision.add) {
        occupied.add(row);
        if (!byName.containsKey(key)) newSubjects.add(key);
      }
      items.add((slot: row, decision: decision));
    }
    return TimetablePreview._(
      semesterId,
      List.unmodifiable(items),
      Set.unmodifiable(newSubjects),
    );
  }

  static TimetablePreview load(
    Isar db,
    int semesterId,
    List<SharedClass> rows,
  ) {
    return db.txnSync(
      () => TimetablePreview.plan(
        semesterId,
        rows,
        db.subjects.filter().semesterIdEqualTo(semesterId).findAllSync(),
        db.schedules.filter().semesterIdEqualTo(semesterId).findAllSync(),
      ),
    );
  }

  /// Re-check the preview under the write lock. No overwrites or partial saves.
  Future<int> save(
    Isar db, {
    required double goal,
    required bool Function() stillActive,
  }) async {
    if (added == 0) return 0;
    return db.writeTxn(() async {
      final subjects = await db.subjects
          .filter()
          .semesterIdEqualTo(semesterId)
          .findAll();
      final slots = await db.schedules
          .filter()
          .semesterIdEqualTo(semesterId)
          .findAll();
      final check = TimetablePreview.plan(
        semesterId,
        items.map((i) => i.slot).toList(),
        subjects,
        slots,
      );
      if (await db.semesters.get(semesterId) == null ||
          !stillActive() ||
          check.newSubjects.length != newSubjects.length ||
          !check.newSubjects.containsAll(newSubjects) ||
          !check.items.asMap().entries.every(
            (e) => e.value.decision == items[e.key].decision,
          )) {
        throw StateError('Timetable changed. Scan again to review.');
      }
      final ids = {for (final s in subjects) _key(s.name): s.id};
      final next = <int, int>{};
      for (final old in slots) {
        if (old.order >= (next[old.dayOfWeek] ?? 0)) {
          next[old.dayOfWeek] = old.order + 1;
        }
      }
      const palette = [
        0xff1565c0,
        0xff00897b,
        0xff7e57c2,
        0xffc05621,
        0xffad285b,
      ];
      for (final item in items) {
        if (item.decision != SlotDecision.add) continue;
        final row = item.slot;
        final key = _key(row.name);
        ids[key] ??= await db.subjects.put(
          Subject()
            ..semesterId = semesterId
            ..name = row.name
            ..goalPercentage = goal
            ..colorValue = palette[ids.length % palette.length],
        );
        final order = next[row.day] ?? 0;
        await db.schedules.put(
          Schedule()
            ..semesterId = semesterId
            ..subjectId = ids[key]!
            ..dayOfWeek = row.day
            ..startTime = row.start
            ..endTime = row.end
            ..order = order
            ..type = row.type
            ..room = row.room.isEmpty ? null : row.room,
        );
        next[row.day] = order + 1;
      }
      if (!stillActive()) throw StateError('Semester changed.');
      return added;
    });
  }
}
