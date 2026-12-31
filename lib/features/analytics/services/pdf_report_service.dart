import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/analytics_state.dart';
import '../models/analytics_trend.dart';

class PdfReportService {
  // Ocean Slate PDF palette
  static const _primary = PdfColor.fromInt(0xFF0F6E7A);
  static const _primarySoft = PdfColor.fromInt(0xFFE6F4F6);
  static const _ink = PdfColor.fromInt(0xFF0E1B1E);
  static const _muted = PdfColor.fromInt(0xFF4D6065);
  static const _border = PdfColor.fromInt(0xFFDCE7E9);
  static const _surface = PdfColor.fromInt(0xFFF5F8F9);
  static const _success = PdfColor.fromInt(0xFF047857);
  static const _successSoft = PdfColor.fromInt(0xFFD1FAE5);
  static const _warning = PdfColor.fromInt(0xFFB45309);
  static const _warningSoft = PdfColor.fromInt(0xFFFEF3C7);
  static const _danger = PdfColor.fromInt(0xFFBE123C);
  static const _dangerSoft = PdfColor.fromInt(0xFFFEE2E2);

  static PdfColor _statusColor(double pct, double goal) {
    if (pct >= goal) return _success;
    if (pct >= goal - 10) return _warning;
    return _danger;
  }

  static PdfColor _statusBg(double pct, double goal) {
    if (pct >= goal) return _successSoft;
    if (pct >= goal - 10) return _warningSoft;
    return _dangerSoft;
  }

  static String _trendLabel(AnalyticsTrend trend) => switch (trend) {
    AnalyticsTrend.improving => 'Improving',
    AnalyticsTrend.declining => 'Declining',
    AnalyticsTrend.stable => 'Stable',
    AnalyticsTrend.insufficientData => '—',
  };

  /// Generates and returns an attendance report as PDF bytes.
  static Future<Uint8List> generateReport({
    required AnalyticsState state,
    required String semesterName,
    required double goal,
    bool isDetailed = false,
  }) async {
    final pdf = pw.Document();
    final font = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter.ttf'));
    final boldFont = pw.Font.ttf(
      await rootBundle.load('assets/fonts/PlusJakartaSans.ttf'),
    );
    final dateStr = DateFormat('MMMM d, yyyy').format(DateTime.now());

    final summary = state.overallSummary;
    final forecast = state.overallForecast;
    final effectivePresent = summary?.effectivePresent ?? 0;
    final effectiveTotal = summary?.effectiveTotal ?? 0;
    final overallPct = effectiveTotal > 0
        ? (effectivePresent / effectiveTotal * 100)
        : 0.0;
    final goalLabel = NumberFormat('0.##').format(goal);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 32, 32, 40),
        theme: pw.ThemeData.withFont(base: font, bold: boldFont),
        footer: (context) => _buildFooter(context, font, dateStr),
        build: (context) => [
          // ── Hero Header ────────────────────────────────────────────────────
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 18,
            ),
            decoration: pw.BoxDecoration(
              color: _primary,
              borderRadius: pw.BorderRadius.circular(14),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Attendify',
                      style: pw.TextStyle(
                        font: boldFont,
                        fontSize: 22,
                        color: PdfColors.white,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      isDetailed
                          ? 'Detailed Attendance Report'
                          : 'Attendance Summary Report',
                      style: const pw.TextStyle(
                        fontSize: 11,
                        color: PdfColors.white,
                      ),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.white,
                        borderRadius: pw.BorderRadius.circular(10),
                      ),
                      child: pw.Text(
                        semesterName,
                        style: pw.TextStyle(
                          font: boldFont,
                          fontSize: 10,
                          color: _primary,
                        ),
                      ),
                    ),
                    pw.SizedBox(height: 6),
                    pw.Text(
                      'Generated $dateStr',
                      style: const pw.TextStyle(
                        fontSize: 9,
                        color: PdfColors.white,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          pw.SizedBox(height: 18),

          // ── Overall Summary KPI Cards ──────────────────────────────────────
          _sectionHeading('Overall Performance', boldFont),
          pw.SizedBox(height: 8),
          pw.Row(
            children: [
              _buildSummaryCard(
                label: 'Overall (Goal $goalLabel%)',
                value: effectiveTotal == 0
                    ? '—'
                    : '${overallPct.toStringAsFixed(1)}%',
                subLabel: effectiveTotal == 0
                    ? 'No records'
                    : (overallPct >= goal ? 'On target' : 'Below target'),
                color: effectiveTotal == 0
                    ? _muted
                    : _statusColor(overallPct, goal),
                bgColor: effectiveTotal == 0
                    ? _surface
                    : _statusBg(overallPct, goal),
                boldFont: boldFont,
                font: font,
              ),
              pw.SizedBox(width: 8),
              _buildSummaryCard(
                label: 'Attended',
                value: '$effectivePresent / $effectiveTotal',
                subLabel: 'Effective classes',
                color: _success,
                bgColor: _surface,
                boldFont: boldFont,
                font: font,
              ),
              pw.SizedBox(width: 8),
              _buildSummaryCard(
                label: 'Missed',
                value: '${summary?.totalAbsentRecords ?? 0}',
                subLabel:
                    '${summary?.totalMedicalRecords ?? 0} medical · ${summary?.totalHolidayRecords ?? 0} holiday',
                color: _danger,
                bgColor: _surface,
                boldFont: boldFont,
                font: font,
              ),
              pw.SizedBox(width: 8),
              _buildSummaryCard(
                label: (forecast?.classesNeededToReachGoal ?? 0) > 0
                    ? 'Classes Needed'
                    : 'Safe Bunks Left',
                value: (forecast?.classesNeededToReachGoal ?? 0) > 0
                    ? '${forecast!.classesNeededToReachGoal}'
                    : (forecast?.safeBunksRemaining ?? 0) < 0
                    ? 'No goal'
                    : '${forecast?.safeBunksRemaining ?? 0}',
                subLabel: (forecast?.classesNeededToReachGoal ?? 0) > 0
                    ? 'To reach $goalLabel%'
                    : 'Buffer available',
                color: _primary,
                bgColor: _primarySoft,
                boldFont: boldFont,
                font: font,
              ),
            ],
          ),

          pw.SizedBox(height: 20),

          // ── Subject Breakdown Table ────────────────────────────────────────
          _sectionHeading('Subject Breakdown', boldFont),
          pw.SizedBox(height: 8),
          pw.Table(
            border: pw.TableBorder.all(color: _border, width: 0.6),
            columnWidths: {
              0: const pw.FlexColumnWidth(2.8),
              1: const pw.FlexColumnWidth(1.3),
              2: const pw.FlexColumnWidth(1.3),
              3: const pw.FlexColumnWidth(1.2),
              4: const pw.FlexColumnWidth(1.1),
              5: const pw.FlexColumnWidth(1.2),
            },
            children: [
              pw.TableRow(
                repeat: true,
                decoration: const pw.BoxDecoration(color: _primary),
                children: [
                  _tableCell('Subject', font: boldFont, isHeader: true),
                  _tableCell('Lecture', font: boldFont, isHeader: true),
                  _tableCell('Lab', font: boldFont, isHeader: true),
                  _tableCell('Attended', font: boldFont, isHeader: true),
                  _tableCell('Rate', font: boldFont, isHeader: true),
                  _tableCell('Buffer / Trend', font: boldFont, isHeader: true),
                ],
              ),
              ...state.subjectStats.asMap().entries.map((entry) {
                final i = entry.key;
                final stats = entry.value;
                final sTotal = stats.summary.effectiveTotal;
                final sPresent = stats.summary.effectivePresent;
                final pct = sTotal > 0 ? sPresent / sTotal * 100 : 0.0;
                final rowColor = i % 2 == 0 ? PdfColors.white : _surface;
                final sGoal = stats.subject.goalPercentage;
                final subNote =
                    'Goal ${NumberFormat('0.##').format(sGoal)}%${stats.subject.isIncludedInOverall ? '' : ' · Excl.'}';
                final lecStr = stats.lectureSummary.effectiveTotal == 0
                    ? '—'
                    : '${stats.lectureSummary.effectivePresent}/${stats.lectureSummary.effectiveTotal}';
                final labStr = stats.labSummary.effectiveTotal == 0
                    ? '—'
                    : '${stats.labSummary.effectivePresent}/${stats.labSummary.effectiveTotal}';
                final bufferStr = stats.forecast.classesNeededToReachGoal > 0
                    ? 'Need ${stats.forecast.classesNeededToReachGoal}'
                    : stats.forecast.safeBunksRemaining < 0
                    ? 'No goal'
                    : '${stats.forecast.safeBunksRemaining} safe';
                final trendStr = _trendLabel(stats.trend);

                return pw.TableRow(
                  decoration: pw.BoxDecoration(color: rowColor),
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            stats.subject.name,
                            style: pw.TextStyle(
                              font: boldFont,
                              fontSize: 9,
                              color: _ink,
                            ),
                          ),
                          pw.SizedBox(height: 2),
                          pw.Text(
                            subNote,
                            style: const pw.TextStyle(
                              fontSize: 7.5,
                              color: _muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _tableCell(lecStr, font: font),
                    _tableCell(labStr, font: font),
                    _tableCell('$sPresent / $sTotal', font: font),
                    _tableCell(
                      sTotal == 0 ? '—' : '${pct.toStringAsFixed(1)}%',
                      font: boldFont,
                      textColor: sTotal == 0
                          ? _muted
                          : _statusColor(pct, sGoal),
                    ),
                    _tableCell('$bufferStr\n$trendStr', font: font),
                  ],
                );
              }),
            ],
          ),

          // ── Monthly & Day-of-Week Trends ───────────────────────────────────
          if (state.monthlyTrends.isNotEmpty ||
              state.dayOfWeekTrends.isNotEmpty) ...[
            pw.SizedBox(height: 20),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                if (state.monthlyTrends.isNotEmpty)
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        _sectionHeading('Monthly Trend', boldFont),
                        pw.SizedBox(height: 8),
                        ...state.monthlyTrends.map(
                          (m) => _trendBarRow(
                            label: DateFormat(
                              'MMM yyyy',
                            ).format(DateTime(m.year, m.month)),
                            pct: trendDisplayPercent(m.percentage),
                            countText: '${m.presentCount}/${m.totalCount}',
                            goal: goal,
                            font: font,
                            boldFont: boldFont,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (state.monthlyTrends.isNotEmpty &&
                    state.dayOfWeekTrends.isNotEmpty)
                  pw.SizedBox(width: 18),
                if (state.dayOfWeekTrends.isNotEmpty)
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        _sectionHeading('Weekday Pattern', boldFont),
                        pw.SizedBox(height: 8),
                        ...state.dayOfWeekTrends.map(
                          (d) => _trendBarRow(
                            label: const [
                              'Mon',
                              'Tue',
                              'Wed',
                              'Thu',
                              'Fri',
                              'Sat',
                              'Sun',
                            ][(d.weekday - 1).clamp(0, 6)],
                            pct: trendDisplayPercent(d.percentage),
                            countText: '${d.presentCount}/${d.totalCount}',
                            goal: goal,
                            font: font,
                            boldFont: boldFont,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],

          // ── Planner Summary ────────────────────────────────────────────────
          if (state.plannerMetrics != null &&
              state.plannerMetrics!.totalTasks > 0) ...[
            pw.SizedBox(height: 18),
            _sectionHeading('Academic Planner Summary', boldFont),
            pw.SizedBox(height: 8),
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: _surface,
                border: pw.Border.all(color: _border, width: 0.6),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Completed: ${state.plannerMetrics!.completedTasks} / ${state.plannerMetrics!.totalTasks}',
                    style: pw.TextStyle(
                      font: boldFont,
                      fontSize: 10,
                      color: _ink,
                    ),
                  ),
                  pw.Text(
                    'Overdue: ${state.plannerMetrics!.overdueTasks}',
                    style: pw.TextStyle(
                      font: boldFont,
                      fontSize: 10,
                      color: state.plannerMetrics!.overdueTasks > 0
                          ? _danger
                          : _muted,
                    ),
                  ),
                  pw.Text(
                    'Upcoming: ${state.plannerMetrics!.upcomingTasks}',
                    style: pw.TextStyle(
                      font: font,
                      fontSize: 10,
                      color: _muted,
                    ),
                  ),
                  pw.Text(
                    'Completion: ${(state.plannerMetrics!.completionRate * 100).round()}%',
                    style: pw.TextStyle(
                      font: boldFont,
                      fontSize: 10,
                      color: _primary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );

    // ── Detailed Per-Subject Attendance Logs ────────────────────────────────
    if (isDetailed) {
      for (final subjectStat in state.subjectStats) {
        final subjectAttendances =
            state.allAttendances
                .where((a) => a.subjectId == subjectStat.subject.id)
                .toList()
              ..sort((a, b) => a.date.compareTo(b.date));

        if (subjectAttendances.isEmpty) continue;

        final sTotal = subjectStat.summary.effectiveTotal;
        final sPresent = subjectStat.summary.effectivePresent;
        final sPct = sTotal > 0 ? sPresent / sTotal * 100 : 0.0;

        pdf.addPage(
          pw.MultiPage(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.fromLTRB(32, 32, 32, 40),
            theme: pw.ThemeData.withFont(base: font, bold: boldFont),
            footer: (context) => _buildFooter(context, font, dateStr),
            build: (context) => [
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: pw.BoxDecoration(
                  color: _primarySoft,
                  borderRadius: pw.BorderRadius.circular(10),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      subjectStat.subject.name,
                      style: pw.TextStyle(
                        font: boldFont,
                        fontSize: 14,
                        color: _ink,
                      ),
                    ),
                    pw.Text(
                      sTotal == 0
                          ? 'No records'
                          : '$sPresent/$sTotal (${sPct.toStringAsFixed(1)}%)',
                      style: pw.TextStyle(
                        font: boldFont,
                        fontSize: 11,
                        color: sTotal == 0
                            ? _muted
                            : _statusColor(
                                sPct,
                                subjectStat.subject.goalPercentage,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 12),
              pw.Table(
                border: pw.TableBorder.all(color: _border, width: 0.6),
                columnWidths: {
                  0: const pw.FlexColumnWidth(2),
                  1: const pw.FlexColumnWidth(1.5),
                  2: const pw.FlexColumnWidth(3),
                },
                children: [
                  pw.TableRow(
                    repeat: true,
                    decoration: const pw.BoxDecoration(color: _primary),
                    children: [
                      _tableCell('Date', font: boldFont, isHeader: true),
                      _tableCell('Status', font: boldFont, isHeader: true),
                      _tableCell('Notes', font: boldFont, isHeader: true),
                    ],
                  ),
                  ...subjectAttendances.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final record = entry.value;
                    final dateFormatted = DateFormat(
                      'EEE, MMM d, yyyy',
                    ).format(record.date);
                    final statusName = record.status.name.toUpperCase();
                    final statusColor = switch (record.status.name) {
                      'present' || 'medical' => _success,
                      'absent' => _danger,
                      'holiday' || 'gt' || 'exam' => _primary,
                      _ => _muted,
                    };
                    final rowColor = idx % 2 == 0 ? PdfColors.white : _surface;

                    return pw.TableRow(
                      decoration: pw.BoxDecoration(color: rowColor),
                      children: [
                        _tableCell(dateFormatted, font: font),
                        _tableCell(
                          statusName,
                          font: boldFont,
                          textColor: statusColor,
                        ),
                        _tableCell(record.notes ?? '—', font: font),
                      ],
                    );
                  }),
                ],
              ),
            ],
          ),
        );
      }
    }

    return pdf.save();
  }

  static pw.Widget _sectionHeading(String title, pw.Font boldFont) {
    return pw.Row(
      children: [
        pw.Container(
          width: 4,
          height: 14,
          decoration: pw.BoxDecoration(
            color: _primary,
            borderRadius: pw.BorderRadius.circular(2),
          ),
        ),
        pw.SizedBox(width: 8),
        pw.Text(
          title,
          style: pw.TextStyle(font: boldFont, fontSize: 13, color: _ink),
        ),
      ],
    );
  }

  /// Analytics trends store percentages as fractions (0.8 = 80%).
  /// Convert to the 0-100 scale the trend rows print and draw.
  static double trendDisplayPercent(double fraction) =>
      (fraction * 100).clamp(0, 100).toDouble();

  static pw.Widget _trendBarRow({
    required String label,
    required double pct,
    required String countText,
    required double goal,
    required pw.Font font,
    required pw.Font boldFont,
  }) {
    final barColor = _statusColor(pct, goal);
    final filledFlex = pct.round().clamp(0, 100);
    final emptyFlex = (100 - filledFlex).clamp(0, 100);
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 6),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                label,
                style: pw.TextStyle(font: boldFont, fontSize: 8.5, color: _ink),
              ),
              pw.Text(
                '${pct.toStringAsFixed(1)}% ($countText)',
                style: pw.TextStyle(font: font, fontSize: 8.5, color: _muted),
              ),
            ],
          ),
          pw.SizedBox(height: 3),
          pw.Container(
            height: 5,
            decoration: pw.BoxDecoration(
              color: _border,
              borderRadius: pw.BorderRadius.circular(3),
            ),
            child: pw.Row(
              children: [
                if (filledFlex > 0)
                  pw.Expanded(
                    flex: filledFlex,
                    child: pw.Container(
                      decoration: pw.BoxDecoration(
                        color: barColor,
                        borderRadius: pw.BorderRadius.circular(3),
                      ),
                    ),
                  ),
                if (emptyFlex > 0)
                  pw.Expanded(flex: emptyFlex, child: pw.SizedBox()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildFooter(
    pw.Context context,
    pw.Font font,
    String dateStr,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(top: 8),
      decoration: const pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: _border, width: 0.6)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Generated by Attendify · $dateStr',
            style: pw.TextStyle(font: font, fontSize: 8, color: _muted),
          ),
          pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: pw.TextStyle(font: font, fontSize: 8, color: _muted),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildSummaryCard({
    required String label,
    required String value,
    required String subLabel,
    required PdfColor color,
    required PdfColor bgColor,
    required pw.Font boldFont,
    required pw.Font font,
  }) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 10, horizontal: 9),
        decoration: pw.BoxDecoration(
          color: bgColor,
          border: pw.Border.all(color: _border, width: 0.8),
          borderRadius: pw.BorderRadius.circular(10),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              label,
              style: pw.TextStyle(font: font, fontSize: 8, color: _muted),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              value,
              style: pw.TextStyle(font: boldFont, fontSize: 15, color: color),
            ),
            pw.SizedBox(height: 2),
            pw.Text(
              subLabel,
              style: pw.TextStyle(font: font, fontSize: 7.5, color: _muted),
            ),
          ],
        ),
      ),
    );
  }

  static pw.Widget _tableCell(
    String text, {
    required pw.Font font,
    bool isHeader = false,
    PdfColor? textColor,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          font: font,
          fontSize: isHeader ? 9 : 8.5,
          color: isHeader ? PdfColors.white : (textColor ?? _ink),
        ),
      ),
    );
  }
}
