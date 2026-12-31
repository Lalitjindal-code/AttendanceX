import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:attendify/core/enums/lecture_type.dart';
import 'package:attendify/features/schedule/services/ocr_timetable_service.dart';

void main() {
  group('OcrTimetableService.parseGridLayout (SATI timetable format)', () {
    test(
      'parses 12h PM headers, excludes lunch break, merges 2h lab cells, and resolves subject & faculty legends',
      () {
        // Geometry modeled directly after SATI Vidisha B.Tech III Sem CSE-AIADS timetable
        final lines = <OcrTextLine>[
          // Header row (y = 100..120)
          const OcrTextLine(
            text: 'DAY',
            boundingBox: Rect.fromLTWH(20, 100, 60, 20),
          ),
          const OcrTextLine(
            text: '10:30-11:30',
            boundingBox: Rect.fromLTWH(100, 100, 100, 20),
          ),
          const OcrTextLine(
            text: '11:30-12:30',
            boundingBox: Rect.fromLTWH(220, 100, 100, 20),
          ),
          const OcrTextLine(
            text: '12:30-01:30',
            boundingBox: Rect.fromLTWH(340, 100, 100, 20),
          ),
          const OcrTextLine(
            text: '01:30-02:30',
            boundingBox: Rect.fromLTWH(460, 100, 70, 20),
          ),
          const OcrTextLine(
            text: '02:30-03:30',
            boundingBox: Rect.fromLTWH(550, 100, 100, 20),
          ),
          const OcrTextLine(
            text: '03:30-04:30',
            boundingBox: Rect.fromLTWH(670, 100, 100, 20),
          ),
          const OcrTextLine(
            text: '04:30-05:30',
            boundingBox: Rect.fromLTWH(790, 100, 100, 20),
          ),

          // Lunch break label in 01:30-02:30 column
          const OcrTextLine(
            text: 'Lunch Break',
            boundingBox: Rect.fromLTWH(470, 260, 50, 60),
          ),

          // MON (y = 140..195)
          const OcrTextLine(
            text: 'MON',
            boundingBox: Rect.fromLTWH(25, 160, 45, 20),
          ),
          const OcrTextLine(
            text: 'AI-302',
            boundingBox: Rect.fromLTWH(130, 145, 50, 14),
          ),
          const OcrTextLine(
            text: 'RK',
            boundingBox: Rect.fromLTWH(142, 162, 24, 14),
          ),
          const OcrTextLine(
            text: 'Lab-VVNCC(Z-1)',
            boundingBox: Rect.fromLTWH(105, 179, 95, 14),
          ),
          const OcrTextLine(
            text: 'AI-303',
            boundingBox: Rect.fromLTWH(370, 145, 50, 14),
          ),
          const OcrTextLine(
            text: 'SC',
            boundingBox: Rect.fromLTWH(382, 162, 24, 14),
          ),
          const OcrTextLine(
            text: '(Room No 104)',
            boundingBox: Rect.fromLTWH(345, 179, 95, 14),
          ),
          const OcrTextLine(
            text: 'MAB-301',
            boundingBox: Rect.fromLTWH(695, 145, 60, 14),
          ),
          const OcrTextLine(
            text: 'PLP',
            boundingBox: Rect.fromLTWH(708, 162, 30, 14),
          ),
          const OcrTextLine(
            text: '(Room No 105)',
            boundingBox: Rect.fromLTWH(675, 179, 95, 14),
          ),

          // WED (y = 280..335) with merged 2-hour lab across 02:30-03:30 and 03:30-04:30
          const OcrTextLine(
            text: 'WED',
            boundingBox: Rect.fromLTWH(25, 300, 45, 20),
          ),
          const OcrTextLine(
            text: 'MAB-301',
            boundingBox: Rect.fromLTWH(125, 285, 60, 14),
          ),
          const OcrTextLine(
            text: 'PLP',
            boundingBox: Rect.fromLTWH(138, 302, 30, 14),
          ),
          const OcrTextLine(
            text: '(Room No 209)',
            boundingBox: Rect.fromLTWH(105, 319, 95, 14),
          ),
          // Merged cell centered around x=660 spanning 550..770
          const OcrTextLine(
            text: 'AI-306',
            boundingBox: Rect.fromLTWH(565, 285, 190, 14),
          ),
          const OcrTextLine(
            text: 'SMD',
            boundingBox: Rect.fromLTWH(645, 302, 35, 14),
          ),
          const OcrTextLine(
            text: 'Lab-CSE',
            boundingBox: Rect.fromLTWH(625, 319, 75, 14),
          ),

          // Faculty legend below grid (y = 420)
          const OcrTextLine(
            text:
                'PLP- Prof. Poonam Lata Prabhakar ,RK-Dr. Rashi Kumar , SC-Dr. Shaila Chugh, SMD-Prof. S. D.',
            boundingBox: Rect.fromLTWH(20, 420, 800, 16),
          ),

          // Subject legend below grid (y = 450..)
          const OcrTextLine(
            text: 'MAB-301 - Discrete Mathematics',
            boundingBox: Rect.fromLTWH(20, 450, 260, 16),
          ),
          const OcrTextLine(
            text: 'AI-302 - Artificial Intelligence',
            boundingBox: Rect.fromLTWH(20, 470, 260, 16),
          ),
          const OcrTextLine(
            text: 'AI-303-OOPS with JAVA',
            boundingBox: Rect.fromLTWH(20, 490, 260, 16),
          ),
          const OcrTextLine(
            text: 'AI-306- Web Application Development',
            boundingBox: Rect.fromLTWH(20, 510, 300, 16),
          ),
        ];

        final entries = OcrTimetableService.parseGridLayout(lines);

        expect(entries.length, 5);

        // MON 10:30-11:30 AI-302 -> Artificial Intelligence, Lab-VVNCC(Z-1), Dr. Rashi Kumar
        final mon1 = entries[0];
        expect(mon1.dayOfWeek, 1);
        expect(mon1.startTime, '10:30');
        expect(mon1.endTime, '11:30');
        expect(mon1.subjectName, 'Artificial Intelligence');
        expect(mon1.subjectCode, 'AI-302');
        expect(mon1.room, 'Lab-VVNCC(Z-1)');
        expect(mon1.faculty, 'Dr. Rashi Kumar');
        expect(mon1.type, LectureType.lab);

        // MON 12:30-13:30 AI-303 -> OOPS with JAVA, Room No 104, Dr. Shaila Chugh
        final mon2 = entries[1];
        expect(mon2.dayOfWeek, 1);
        expect(mon2.startTime, '12:30');
        expect(mon2.endTime, '13:30');
        expect(mon2.subjectName, 'OOPS with JAVA');
        expect(mon2.room, 'Room No 104');
        expect(mon2.faculty, 'Dr. Shaila Chugh');
        expect(mon2.type, LectureType.lecture);

        // MON 15:30-16:30 MAB-301 -> Discrete Mathematics
        final mon3 = entries[2];
        expect(mon3.dayOfWeek, 1);
        expect(mon3.startTime, '15:30');
        expect(mon3.endTime, '16:30');
        expect(mon3.subjectName, 'Discrete Mathematics');
        expect(mon3.faculty, 'Prof. Poonam Lata Prabhakar');

        final wedMorning = entries[3];
        expect(wedMorning.dayOfWeek, 3);
        expect(wedMorning.startTime, '10:30');
        expect(wedMorning.endTime, '11:30');
        expect(wedMorning.subjectName, 'Discrete Mathematics');
        expect(wedMorning.room, 'Room No 209');

        // WED 14:30-16:30 merged 2h lab AI-306 -> Web Application Development
        final wedLab = entries[4];
        expect(wedLab.dayOfWeek, 3);
        expect(wedLab.startTime, '14:30');
        expect(wedLab.endTime, '16:30');
        expect(wedLab.subjectName, 'Web Application Development');
        expect(wedLab.room, 'Lab-CSE');
        expect(wedLab.type, LectureType.lab);
      },
    );
  });

  group('AM/PM handling', () {
    test('explicit AM stays morning, explicit PM becomes evening', () {
      final morning = OcrTimetableService.parseText(
        'Monday\nMaths 07:00 AM - 08:00 AM',
      );
      expect(morning.single.startTime, '07:00');
      expect(morning.single.endTime, '08:00');

      final evening = OcrTimetableService.parseText(
        'Monday\nMaths 08:00 PM - 09:00 PM',
      );
      expect(evening.single.startTime, '20:00');
      expect(evening.single.endTime, '21:00');
    });

    test('empty and garbage text produce no entries', () {
      expect(OcrTimetableService.parseText(''), isEmpty);
      expect(OcrTimetableService.parseText('hello world\nno classes'), isEmpty);
    });

    test('acronyms are preserved in subject names', () {
      final entries = OcrTimetableService.parseText(
        'Monday\nAI DBMS 10:00 - 11:00',
      );
      expect(entries.single.subjectName, 'AI DBMS');
    });

    test('single meridiem is inherited by the other endpoint', () {
      final entries = OcrTimetableService.parseText(
        'Monday\nMaths 07:00 - 08:00 AM',
      );
      expect(entries.single.startTime, '07:00');
      expect(entries.single.endTime, '08:00');
    });
  });
}
