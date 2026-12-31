import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import '../../../core/enums/lecture_type.dart';

/// Lightweight text-line abstraction for 2D grid parsing (also unit-testable
/// without ML Kit platform channels).
class OcrTextLine {
  final String text;
  final Rect boundingBox;

  const OcrTextLine({required this.text, required this.boundingBox});
}

/// Represents a single parsed schedule entry extracted from a timetable image.
class ParsedScheduleEntry {
  final String subjectName;
  final String? subjectCode;
  final int dayOfWeek; // 1=Mon ... 7=Sun
  final String startTime; // "HH:mm"
  final String endTime; // "HH:mm"
  final String? room;
  final String? faculty;
  final LectureType type;

  ParsedScheduleEntry({
    required this.subjectName,
    this.subjectCode,
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    this.room,
    this.faculty,
    this.type = LectureType.lecture,
  });

  ParsedScheduleEntry copyWith({
    String? subjectName,
    String? subjectCode,
    int? dayOfWeek,
    String? startTime,
    String? endTime,
    String? room,
    String? faculty,
    LectureType? type,
  }) {
    return ParsedScheduleEntry(
      subjectName: subjectName ?? this.subjectName,
      subjectCode: subjectCode ?? this.subjectCode,
      dayOfWeek: dayOfWeek ?? this.dayOfWeek,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      room: room ?? this.room,
      faculty: faculty ?? this.faculty,
      type: type ?? this.type,
    );
  }
}

class _TimeColumn {
  final String start;
  final String end;
  final Rect rect;
  bool isBreak = false;
  double bandLeft = 0;
  double bandRight = 0;

  _TimeColumn({required this.start, required this.end, required this.rect});
}

class _DayRow {
  final int day;
  final Rect rect;
  double bandTop = 0;
  double bandBottom = 0;

  _DayRow({required this.day, required this.rect});
}

class OcrTimetableService {
  static final _textRecognizer = TextRecognizer();

  static const _dayMap = {
    'mon': 1,
    'monday': 1,
    'tue': 2,
    'tues': 2,
    'tuesday': 2,
    'wed': 3,
    'wednesday': 3,
    'thu': 4,
    'thur': 4,
    'thurs': 4,
    'thursday': 4,
    'fri': 5,
    'friday': 5,
    'sat': 6,
    'saturday': 6,
    'sun': 7,
    'sunday': 7,
  };

  static const _dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  static final _timePattern = RegExp(
    r'(\d{1,2}[:\.]\d{2})\s*(AM|PM)?\s*[-–—to]+\s*(\d{1,2}[:\.]\d{2})\s*(AM|PM)?',
    caseSensitive: false,
  );
  static final _courseCodePattern = RegExp(
    r'\b([A-Za-z]{2,5})[-\s]?(\d{2,4})\b',
  );
  static final _subjectLegendPattern = RegExp(
    r'^\s*([A-Za-z]{2,5}[-\s]?\d{2,4})\s*[-–:]\s*(.+?)\s*$',
  );
  static final _facultyPairPattern = RegExp(
    r'^\s*([A-Z]{2,5})\s*[-–:]\s*(.+?)\s*$',
  );

  /// Extracts raw text from the given image file using ML Kit.
  static Future<String> extractText(File imageFile) async {
    final inputImage = InputImage.fromFile(imageFile);
    final recognizedText = await _textRecognizer.processImage(inputImage);
    return recognizedText.text;
  }

  /// Advanced 2D Spatial Grid + Legend Parsing.
  /// Uses ML Kit's bounding boxes to accurately map classes to Days, Times
  /// (including merged multi-hour lab slots), Room, Faculty, and Subject Legend.
  static Future<List<ParsedScheduleEntry>> parseImageAdvanced(
    File imageFile,
  ) async {
    final inputImage = InputImage.fromFile(imageFile);
    final recognizedText = await _textRecognizer.processImage(inputImage);

    final lines = <OcrTextLine>[];
    for (final block in recognizedText.blocks) {
      for (final line in block.lines) {
        if (line.text.trim().isNotEmpty) {
          lines.add(
            OcrTextLine(text: line.text.trim(), boundingBox: line.boundingBox),
          );
        }
      }
    }

    return parseGridLayout(lines, fallbackText: recognizedText.text);
  }

  /// Pure 2D spatial grid + bottom legend parser.
  static List<ParsedScheduleEntry> parseGridLayout(
    List<OcrTextLine> lines, {
    String? fallbackText,
  }) {
    if (lines.isEmpty) {
      return fallbackText != null ? parseText(fallbackText) : [];
    }

    final timeColumns = <_TimeColumn>[];
    final dayRows = <_DayRow>[];
    final breakLines = <OcrTextLine>[];

    // 1. Identify Time Columns, Day Rows, and Break indicators
    for (final line in lines) {
      final raw = line.text.trim();
      final lower = raw.toLowerCase();

      final timeMatch = _timePattern.firstMatch(raw);
      if (timeMatch != null) {
        final normalized = _normalizeTimeRange(
          timeMatch.group(1)!,
          timeMatch.group(3)!,
          startMeridiem: timeMatch.group(2),
          endMeridiem: timeMatch.group(4),
        );
        timeColumns.add(
          _TimeColumn(
            start: normalized.$1,
            end: normalized.$2,
            rect: line.boundingBox,
          ),
        );
        continue;
      }

      if (_matchDay(lower) case final day?) {
        dayRows.add(_DayRow(day: day, rect: line.boundingBox));
        continue;
      }

      if (lower.contains('lunch') ||
          lower.contains('recess') ||
          lower == 'break') {
        breakLines.add(line);
      }
    }

    if (timeColumns.isEmpty || dayRows.isEmpty) {
      final rawText = fallbackText ?? lines.map((l) => l.text).join('\n');
      return parseText(rawText);
    }

    timeColumns.sort((a, b) => a.rect.left.compareTo(b.rect.left));
    dayRows.sort((a, b) => a.rect.top.compareTo(b.rect.top));

    // Compute horizontal column bands
    for (var i = 0; i < timeColumns.length; i++) {
      final col = timeColumns[i];
      final leftNeighbor = i > 0 ? timeColumns[i - 1] : null;
      final rightNeighbor = i < timeColumns.length - 1
          ? timeColumns[i + 1]
          : null;
      final width = math.max(col.rect.width, 40.0);

      col.bandLeft = leftNeighbor == null
          ? col.rect.left - width * 0.45
          : (leftNeighbor.rect.center.dx + col.rect.center.dx) / 2.0;
      col.bandRight = rightNeighbor == null
          ? col.rect.right + width * 0.45
          : (col.rect.center.dx + rightNeighbor.rect.center.dx) / 2.0;
    }

    // Mark lunch / break columns
    for (final br in breakLines) {
      final cx = br.boundingBox.center.dx;
      for (final col in timeColumns) {
        if (cx >= col.bandLeft && cx <= col.bandRight) {
          col.isBreak = true;
          break;
        }
      }
    }

    // Compute vertical row bands
    for (var i = 0; i < dayRows.length; i++) {
      final row = dayRows[i];
      final prev = i > 0 ? dayRows[i - 1] : null;
      final next = i < dayRows.length - 1 ? dayRows[i + 1] : null;
      final height = math.max(row.rect.height, 36.0);

      row.bandTop = prev == null
          ? row.rect.top - height * 0.9
          : (prev.rect.center.dy + row.rect.center.dy) / 2.0;
      row.bandBottom = next == null
          ? row.rect.bottom + height * 0.9
          : (row.rect.center.dy + next.rect.center.dy) / 2.0;
    }

    final headerBottom = timeColumns.map((c) => c.rect.bottom).reduce(math.max);
    final gridBottom = dayRows.map((r) => r.bandBottom).reduce(math.max);
    final dayColRight = dayRows.map((r) => r.rect.right).reduce(math.max);

    // 2. Parse Subject Legend & Faculty Legend (typically below the grid)
    final subjectLegend = <String, String>{};
    final facultyLegend = <String, String>{};

    for (final line in lines) {
      final text = line.text.trim();
      final inLegendArea = line.boundingBox.top > gridBottom - 4;
      final subjMatch = _subjectLegendPattern.firstMatch(text);
      if (subjMatch != null &&
          (inLegendArea || text.contains(' - ') || text.contains('-'))) {
        final code = _normalizeCourseCode(subjMatch.group(1)!);
        final name = subjMatch.group(2)!.trim();
        // Avoid accidentally treating "AI-304 LAB" as a legend entry
        if (name.length >= 3 && !name.toLowerCase().startsWith('lab')) {
          subjectLegend[code] = name;
          continue;
        }
      }

      if (inLegendArea || text.contains('Prof.') || text.contains('Dr.')) {
        for (final part in text.split(',')) {
          final facMatch = _facultyPairPattern.firstMatch(part.trim());
          if (facMatch != null) {
            final initials = facMatch.group(1)!.trim().toUpperCase();
            final fullName = facMatch.group(2)!.trim();
            if (fullName.length >= 3) {
              facultyLegend[initials] = fullName;
            }
          }
        }
      }
    }

    // 3. Collect grid content lines (inside row bands, right of day column)
    final gridLines = lines.where((l) {
      final box = l.boundingBox;
      return box.center.dy > headerBottom &&
          box.center.dy <= gridBottom &&
          box.center.dx > dayColRight - 4;
    }).toList();

    // Group lines by day row, and identify course code lines
    final entries = <ParsedScheduleEntry>[];

    for (final row in dayRows) {
      final rowLines =
          gridLines
              .where(
                (l) =>
                    l.boundingBox.center.dy >= row.bandTop &&
                    l.boundingBox.center.dy <= row.bandBottom,
              )
              .toList()
            ..sort((a, b) => a.boundingBox.top.compareTo(b.boundingBox.top));

      final courseLines = rowLines
          .where((l) => _extractCourseCode(l.text) != null)
          .toList();

      for (final courseLine in courseLines) {
        final code = _extractCourseCode(courseLine.text);
        if (code == null) continue;

        final box = courseLine.boundingBox;

        // Find sibling lines in this cell (directly below courseLine, horizontally aligned)
        final cellSiblings =
            rowLines.where((other) {
                if (identical(other, courseLine)) return false;
                if (other.boundingBox.top < box.top - 2) return false;
                if (_extractCourseCode(other.text) != null) return false;
                final dx = (other.boundingBox.center.dx - box.center.dx).abs();
                final maxCellHalfWidth = math.max(
                  box.width,
                  _averageColWidth(timeColumns) * 0.9,
                );
                return dx <= maxCellHalfWidth;
              }).toList()
              ..sort((a, b) => a.boundingBox.top.compareTo(b.boundingBox.top));

        // Compute horizontal span across courseLine + its sibling lines
        var cellLeft = box.left;
        var cellRight = box.right;
        for (final sib in cellSiblings) {
          cellLeft = math.min(cellLeft, sib.boundingBox.left);
          cellRight = math.max(cellRight, sib.boundingBox.right);
        }

        // Match overlapping non-break time columns (handles merged 2-hour labs)
        final activeCols = timeColumns.where((c) => !c.isBreak).toList();
        final matchedCols = <_TimeColumn>[];
        for (final col in activeCols) {
          final overlap =
              math.min(cellRight, col.bandRight) -
              math.max(cellLeft, col.bandLeft);
          final colSpan = col.bandRight - col.bandLeft;
          final colCenterInside =
              col.rect.center.dx >= cellLeft && col.rect.center.dx <= cellRight;
          if (colCenterInside || overlap > colSpan * 0.45) {
            matchedCols.add(col);
          }
        }

        if (matchedCols.isEmpty) {
          // Fallback: nearest non-break column by horizontal center
          _TimeColumn? nearest;
          var minDx = double.infinity;
          for (final col in activeCols) {
            final dx = (box.center.dx - col.rect.center.dx).abs();
            if (dx < minDx) {
              minDx = dx;
              nearest = col;
            }
          }
          if (nearest != null) matchedCols.add(nearest);
        }

        if (matchedCols.isEmpty) continue;
        matchedCols.sort((a, b) => a.bandLeft.compareTo(b.bandLeft));

        final startTime = matchedCols.first.start;
        final endTime = matchedCols.last.end;

        // Extract room, faculty, and lab type from cell lines
        String? room;
        String? faculty;
        var isLab =
            courseLine.text.toLowerCase().contains('lab') ||
            matchedCols.length >= 2;

        for (final sib in cellSiblings) {
          final sibText = sib.text.trim();
          final sibLower = sibText.toLowerCase();

          if (sibLower.contains('lab')) {
            isLab = true;
          }

          if (room == null && _looksLikeRoom(sibText)) {
            room = _cleanRoom(sibText);
            continue;
          }

          if (faculty == null && _looksLikeFacultyInitials(sibText)) {
            final key = sibText.toUpperCase();
            faculty = facultyLegend[key] ?? key;
          }
        }

        final subjectName = subjectLegend[code] ?? code;
        entries.add(
          ParsedScheduleEntry(
            subjectName: subjectName,
            subjectCode: code,
            dayOfWeek: row.day,
            startTime: startTime,
            endTime: endTime,
            room: room,
            faculty: faculty,
            type: isLab ? LectureType.lab : LectureType.lecture,
          ),
        );
      }
    }

    final unique = dedupeEntries(entries);

    if (unique.isEmpty) {
      final rawText = fallbackText ?? lines.map((l) => l.text).join('\n');
      return parseText(rawText);
    }

    final result = unique.toList()
      ..sort((a, b) {
        final dayCompare = a.dayOfWeek.compareTo(b.dayOfWeek);
        if (dayCompare != 0) return dayCompare;
        return a.startTime.compareTo(b.startTime);
      });
    return result;
  }

  static double _averageColWidth(List<_TimeColumn> cols) {
    if (cols.isEmpty) return 80.0;
    final total = cols.fold<double>(
      0.0,
      (s, c) => s + (c.bandRight - c.bandLeft),
    );
    return total / cols.length;
  }

  static int? _matchDay(String lower) {
    for (final entry in _dayMap.entries) {
      if (lower == entry.key ||
          lower.startsWith('${entry.key} ') ||
          lower.startsWith('${entry.key}:')) {
        return entry.value;
      }
    }
    return null;
  }

  static const _ignoredCodePrefixes = {
    'no',
    'rm',
    'room',
    'zone',
    'lab',
    'sem',
    'sec',
    'batch',
    'floor',
    'block',
    'hall',
  };

  static String? _extractCourseCode(String text) {
    for (final m in _courseCodePattern.allMatches(text.trim())) {
      final prefix = m.group(1)!.toLowerCase();
      if (_ignoredCodePrefixes.contains(prefix)) continue;
      return '${m.group(1)!.toUpperCase()}-${m.group(2)!}';
    }
    return null;
  }

  static String _normalizeCourseCode(String raw) {
    final m = _courseCodePattern.firstMatch(raw.trim());
    if (m == null) return raw.trim().toUpperCase();
    return '${m.group(1)!.toUpperCase()}-${m.group(2)!}';
  }

  static bool _looksLikeRoom(String text) {
    final lower = text.toLowerCase();
    return lower.contains('room') ||
        lower.contains('lab') ||
        lower.contains('vvncc') ||
        lower.contains('zone') ||
        (text.startsWith('(') && text.endsWith(')'));
  }

  static String _cleanRoom(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('(') && cleaned.endsWith(')')) {
      cleaned = cleaned.substring(1, cleaned.length - 1).trim();
    }
    return cleaned;
  }

  static bool _looksLikeFacultyInitials(String text) {
    return RegExp(r'^[A-Z]{2,5}$').hasMatch(text.trim());
  }

  /// Normalizes a time range to 24-hour "HH:MM".
  ///
  /// Explicit AM/PM always wins ("07:00 AM" stays 07:00, "08:00 PM"
  /// becomes 20:00, "12:00 AM" is 00:00). A meridiem written on only one
  /// endpoint is inherited by the other when that keeps end after start.
  /// With no meridiem at all, college daytime is assumed: hours 1-7 are
  /// PM ("12:30-01:30" -> 12:30-13:30, "02:30-03:30" -> 14:30-15:30).
  static (String, String) _normalizeTimeRange(
    String rawStart,
    String rawEnd, {
    String? startMeridiem,
    String? endMeridiem,
  }) {
    final startMin = _parseMinute(rawStart);
    final endMin = _parseMinute(rawEnd);
    var startHour = _applyMeridiem(_parseHour(rawStart), startMeridiem);
    var endHour = _applyMeridiem(_parseHour(rawEnd), endMeridiem);

    if (startMeridiem == null && endMeridiem != null) {
      final inherited = _applyMeridiem(_parseHour(rawStart), endMeridiem);
      if (inherited * 60 + startMin < endHour * 60 + endMin) {
        startHour = inherited;
      }
    }
    if (endMeridiem == null && startMeridiem != null) {
      final inherited = _applyMeridiem(_parseHour(rawEnd), startMeridiem);
      if (inherited * 60 + endMin > startHour * 60 + startMin) {
        endHour = inherited;
      }
    }
    if (startMeridiem == null && endMeridiem == null) {
      if (startHour >= 1 && startHour <= 7) startHour += 12;
      if (endHour >= 1 && endHour <= 7) endHour += 12;
    }
    if (endHour * 60 + endMin <= startHour * 60 + startMin && endHour < 12) {
      endHour += 12;
    }

    final start =
        '${startHour.toString().padLeft(2, '0')}:${startMin.toString().padLeft(2, '0')}';
    final end =
        '${endHour.toString().padLeft(2, '0')}:${endMin.toString().padLeft(2, '0')}';
    return (start, end);
  }

  static int _applyMeridiem(int hour, String? meridiem) {
    if (meridiem == null) return hour;
    final isPm = meridiem.toUpperCase() == 'PM';
    if (isPm) return hour == 12 ? 12 : hour + 12;
    return hour == 12 ? 0 : hour;
  }

  static int _parseHour(String raw) {
    final cleaned = raw.replaceAll('.', ':').trim();
    final parts = cleaned.split(':');
    return int.tryParse(parts[0]) ?? 9;
  }

  static int _parseMinute(String raw) {
    final cleaned = raw.replaceAll('.', ':').trim();
    final parts = cleaned.split(':');
    if (parts.length < 2) return 0;
    return int.tryParse(parts[1]) ?? 0;
  }

  /// Tries to parse a list of schedule entries from extracted OCR text.
  /// Returns entries sorted by day and time.
  static List<ParsedScheduleEntry> parseText(String rawText) {
    final lines = rawText
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final entries = <ParsedScheduleEntry>[];
    int? currentDay;

    for (final line in lines) {
      final lowerLine = line.toLowerCase();

      for (final entry in _dayMap.entries) {
        if (lowerLine == entry.key ||
            lowerLine.startsWith('${entry.key} ') ||
            lowerLine.startsWith('${entry.key}:')) {
          currentDay = entry.value;
          break;
        }
      }

      final timeMatch = _timePattern.firstMatch(line);
      if (timeMatch != null && currentDay != null) {
        final range = _normalizeTimeRange(
          timeMatch.group(1)!,
          timeMatch.group(3)!,
          startMeridiem: timeMatch.group(2),
          endMeridiem: timeMatch.group(4),
        );

        var subjectPart = line.substring(0, timeMatch.start).trim();
        for (final dayName in _dayNames) {
          if (subjectPart.toLowerCase().startsWith(dayName.toLowerCase())) {
            subjectPart = subjectPart.substring(dayName.length).trim();
            break;
          }
        }
        for (final dayKey in _dayMap.keys) {
          if (subjectPart.toLowerCase().startsWith(dayKey)) {
            subjectPart = subjectPart.substring(dayKey.length).trim();
            break;
          }
        }

        subjectPart = subjectPart.replaceAll(RegExp(r'^[-:,]+'), '').trim();

        if (subjectPart.isNotEmpty && subjectPart.length >= 2) {
          entries.add(
            ParsedScheduleEntry(
              subjectName: _cleanSubjectName(subjectPart),
              dayOfWeek: currentDay,
              startTime: range.$1,
              endTime: range.$2,
            ),
          );
        }
      }
    }

    if (entries.isEmpty) {
      entries.addAll(_tryGlobalParse(lines));
    }
    if (entries.isEmpty) {
      entries.addAll(_tryGridParse(lines));
    }

    entries.sort((a, b) {
      final dayCompare = a.dayOfWeek.compareTo(b.dayOfWeek);
      if (dayCompare != 0) return dayCompare;
      return a.startTime.compareTo(b.startTime);
    });

    return entries;
  }

  static List<ParsedScheduleEntry> _tryGlobalParse(List<String> lines) {
    final entries = <ParsedScheduleEntry>[];

    for (final line in lines) {
      final lowerLine = line.toLowerCase();
      int? foundDay;

      for (final entry in _dayMap.entries) {
        if (lowerLine.contains(entry.key)) {
          foundDay = entry.value;
          break;
        }
      }

      if (foundDay == null) continue;

      final timeMatch = _timePattern.firstMatch(line);
      if (timeMatch != null) {
        final range = _normalizeTimeRange(
          timeMatch.group(1)!,
          timeMatch.group(3)!,
          startMeridiem: timeMatch.group(2),
          endMeridiem: timeMatch.group(4),
        );
        var subjectPart = line.replaceAll(timeMatch.group(0)!, '').trim();
        for (final dayKey in _dayMap.keys) {
          subjectPart = subjectPart.replaceAll(
            RegExp(dayKey, caseSensitive: false),
            '',
          );
        }
        subjectPart = subjectPart.replaceAll(RegExp(r'[-:,|]+'), ' ').trim();

        if (subjectPart.length >= 2) {
          entries.add(
            ParsedScheduleEntry(
              subjectName: _cleanSubjectName(subjectPart),
              dayOfWeek: foundDay,
              startTime: range.$1,
              endTime: range.$2,
            ),
          );
        }
      }
    }
    return entries;
  }

  static List<ParsedScheduleEntry> _tryGridParse(List<String> lines) {
    final entries = <ParsedScheduleEntry>[];
    int? currentDay;

    for (final line in lines) {
      final lowerLine = line.toLowerCase();

      for (final entry in _dayMap.entries) {
        if (lowerLine == entry.key ||
            lowerLine.startsWith('${entry.key} ') ||
            lowerLine.startsWith('${entry.key}:')) {
          currentDay = entry.value;
          break;
        }
      }

      final matches = _courseCodePattern.allMatches(line);
      for (final match in matches) {
        final code = _normalizeCourseCode(match.group(0)!);
        final remainder = line.substring(match.end).toLowerCase().trimLeft();
        final isLab =
            remainder.startsWith('lab') || remainder.startsWith('-lab');

        entries.add(
          ParsedScheduleEntry(
            subjectName: code,
            subjectCode: code,
            dayOfWeek: currentDay ?? 1,
            startTime: '09:00',
            endTime: '10:00',
            type: isLab ? LectureType.lab : LectureType.lecture,
          ),
        );
      }
    }

    return dedupeEntries(entries);
  }

  /// Drops exact duplicate rows only. Parallel batches of the same
  /// subject at the same start time (different end/type/room/faculty)
  /// are real classes and must survive.
  static List<ParsedScheduleEntry> dedupeEntries(
    List<ParsedScheduleEntry> entries,
  ) {
    final unique = <String, ParsedScheduleEntry>{};
    for (final e in entries) {
      final key =
          '${e.dayOfWeek}_${e.subjectName}_${e.startTime}_${e.endTime}_'
          '${e.type.name}_${e.room ?? ''}_${e.faculty ?? ''}';
      unique.putIfAbsent(key, () => e);
    }
    return unique.values.toList();
  }

  static String _cleanSubjectName(String raw) {
    return raw
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .split(' ')
        .map((w) {
          if (w.isEmpty) return '';
          // Preserve acronyms such as AI, DBMS, OS.
          if (w.length > 1 &&
              w == w.toUpperCase() &&
              RegExp(r'[A-Z]').hasMatch(w)) {
            return w;
          }
          return '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}';
        })
        .join(' ');
  }

  static void dispose() {
    _textRecognizer.close();
  }
}
