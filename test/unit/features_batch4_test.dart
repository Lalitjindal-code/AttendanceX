import 'package:attendify/core/models/app_settings.dart';
import 'package:attendify/core/utils/file_name.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/features/simulator/screens/bunk_simulator_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('sanitizeFileNamePart', () {
    test('path separators and spaces cannot break the file name', () {
      expect(sanitizeFileNamePart('Sem 4/2026'), 'Sem_4_2026');
      expect(sanitizeFileNamePart(r'..\..\etc'), 'etc');
      expect(sanitizeFileNamePart('  Odd   Sem  '), 'Odd_Sem');
    });

    test('empty or symbol-only names fall back', () {
      expect(sanitizeFileNamePart(''), 'semester');
      expect(sanitizeFileNamePart('///'), 'semester');
    });
  });

  group('AppSettings.copyWith', () {
    test('nullable dates can be cleared explicitly', () {
      final settings = AppSettings(
        semesterStartDate: DateTime(2026),
        semesterEndDate: DateTime(2026, 6),
        lastBackupDate: DateTime(2026, 2),
      );
      final cleared = settings.copyWith(
        semesterStartDate: null,
        semesterEndDate: null,
        lastBackupDate: null,
      );
      expect(cleared.semesterStartDate, isNull);
      expect(cleared.semesterEndDate, isNull);
      expect(cleared.lastBackupDate, isNull);
      // Omitting them keeps the existing values.
      expect(settings.copyWith().semesterStartDate, DateTime(2026));
    });
  });

  testWidgets('simulator explains when every subject is inactive', (
    tester,
  ) async {
    final semester = Semester()
      ..id = 1
      ..name = 'Semester 4'
      ..startDate = DateTime(2026, 7);
    final inactive = Subject()
      ..id = 1
      ..name = 'Computer Networks'
      ..isActive = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SimulatorPanel(
            semester: semester,
            subjects: [inactive],
            settings: const AppSettings(),
            records: const [],
            banner: false,
          ),
        ),
      ),
    );
    expect(
      find.textContaining('All subjects in this semester are inactive'),
      findsOneWidget,
    );
  });
}
