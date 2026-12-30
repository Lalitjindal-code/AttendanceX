import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/scene_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:collection/collection.dart';
import 'package:showcaseview/showcaseview.dart';
import '../../../core/widgets/banner_ad_widget.dart';
import '../../../core/widgets/native_ad_widget.dart';
import '../../../core/ads/providers/ad_free_provider.dart';
import '../../../database/collections/subject_collection.dart';
import '../../../engines/attendance_engine.dart';
import '../../../navigation/app_routes.dart';
import '../../attendance/providers/attendance_providers.dart';
import '../../dashboard/models/attendance_summary.dart';
import '../../settings/providers/semester_provider.dart';
import '../../settings/providers/settings_provider.dart';
import '../../tutorials/providers/tutorial_provider.dart';
import '../providers/subject_providers.dart';
import '../widgets/subject_card.dart';
import 'subject_form_screen.dart';

typedef Course = ({Subject subject, SubjectAttendanceSummary stats});
final _courses = StreamProvider.autoDispose<List<Course>>((ref) {
  final semester = ref.watch(semesterStateProvider);
  final settings = ref.watch(settingsProvider);
  final subjects = ref.watch(subjectsProvider).requireValue;
  if (semester == null || subjects.isEmpty) return Stream.value([]);
  return ref
      .watch(attendanceRepositoryProvider)
      .watchAll(semester.id)
      .map((records) {
    final groups = groupBy(records, (a) => a.subjectId);
    return [
      for (final s in subjects)
        (
          subject: s,
          stats: AttendanceEngine.calculateSubjectSummary(
              s.id, groups[s.id] ?? const [], settings, semester)
        )
    ];
  });
});

class SubjectsScreen extends ConsumerStatefulWidget {
  const SubjectsScreen({super.key});
  @override
  ConsumerState<SubjectsScreen> createState() => _SubjectsScreenState();
}

class _SubjectsScreenState extends ConsumerState<SubjectsScreen> {
  final addKey = GlobalKey();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !ref.read(subjectsTutorialNotifierProvider)) {
        ShowcaseView.get().startShowCase([addKey]);
        ref.read(subjectsTutorialNotifierProvider.notifier).markShown();
      }
    });
  }

  Future<void> refresh() async {
    try {
      ref.invalidate(subjectsProvider);
      await ref.read(subjectsProvider.future);
      if (!mounted) return;
      ref.invalidate(_courses);
      await ref.read(_courses.future);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not reload subjects.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final subjects = ref.watch(subjectsProvider);
    final semester = ref.watch(semesterStateProvider);
    final data = subjects.hasValue ? ref.watch(_courses) : null;
    final adFree = ref.watch(adFreeProvider);
    return Scaffold(
        appBar: AppBar(title: const Text('Subjects'), actions: [
          Showcase(
              key: addKey,
              description: 'Add a subject and set its attendance goal.',
              child: IconButton.filled(
                  tooltip: 'Add subject',
                  onPressed: semester == null
                      ? null
                      : () => showSubjectFormSheet(context),
                  icon: const Icon(Icons.add_rounded))),
          const SizedBox(width: 12)
        ]),
        body: subjects.hasError || data?.hasError == true
            ? Center(
                child: FilledButton(
                    onPressed: refresh,
                    child: const Text('Retry loading subjects')))
            : data?.hasValue != true
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: refresh,
                    child: CourseList(
                        key: ValueKey(semester?.id),
                        items: data!.requireValue,
                        adFree: adFree,
                        hasSemester: semester != null)));
  }
}

class CourseList extends StatefulWidget {
  const CourseList(
      {super.key,
      required this.items,
      required this.adFree,
      required this.hasSemester,
      this.showBanner = true});
  final List<Course> items;
  final bool adFree, hasSemester, showBanner;
  @override
  State<CourseList> createState() => _CourseListState();
}

class _CourseListState extends State<CourseList> {
  final search = TextEditingController();
  int filter = 0;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  int bucket(Course item) => item.stats.effectiveTotal == 0
      ? 3
      : item.stats.attendancePercentage < item.subject.goalPercentage
          ? 1
          : 2;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    final all = widget.items;
    final query = search.text.trim().toLowerCase();
    final filtered = all
        .where((e) =>
            (filter == 0 || bucket(e) == filter) &&
            '${e.subject.name} ${e.subject.facultyName ?? ''}'
                .toLowerCase()
                .contains(query))
        .toList();
    final counts = [all.length, 0, 0, 0];
    for (final e in all) {
      counts[bucket(e)]++;
    }
    final labels = ['All', 'Below goal', 'On target', 'Unmarked'];
    final ads = !widget.adFree && filtered.length >= 2;
    return CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          if (all.isEmpty)
            SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.auto_stories_rounded, size: 56, color: c.primary),
                  const SizedBox(height: 14),
                  Text(
                      widget.hasSemester
                          ? 'Start your subject list'
                          : 'Set up your semester',
                      style: t.textTheme.titleLarge),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                      onPressed: () {
                        if (widget.hasSemester) {
                          showSubjectFormSheet(context);
                        } else {
                          context.push(AppRoutes.settings);
                        }
                      },
                      icon: const Icon(Icons.add),
                      label: Text(
                          widget.hasSemester ? 'Add subject' : 'Open settings'))
                ])))
          else ...[
            SliverToBoxAdapter(
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SceneCard(
                              scene: CardScene.campus,
                              width: double.infinity,
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(24),
                                  gradient: const LinearGradient(colors: [
                                    Color(0xff142954),
                                    Color(0xff454593)
                                  ])),
                              child: DefaultTextStyle(
                                  style: const TextStyle(
                                      fontFamily: 'PlusJakartaSans',
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                            '${all.length} ${all.length == 1 ? 'subject' : 'subjects'}   ·   ${all.map((e) => e.subject.credits).sum} credits',
                                            style: const TextStyle(
                                                color: Color(0xffd8e4ff))),
                                        const SizedBox(height: 8),
                                        Text('${counts[2]} on target',
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 26)),
                                        const SizedBox(height: 16),
                                        Builder(builder: (context) {
                                          final segments = [
                                            for (final i in [2, 1, 3])
                                              if (counts[i] > 0) i
                                          ];
                                          return ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            child: Row(children: [
                                              for (int idx = 0;
                                                  idx < segments.length;
                                                  idx++) ...[
                                                if (idx > 0)
                                                  const SizedBox(width: 2),
                                                Expanded(
                                                    flex: counts[segments[idx]],
                                                    child: Container(
                                                        height: 9,
                                                        color: [
                                                          Colors.transparent,
                                                          AppColors.absentDark,
                                                          AppColors.presentDark,
                                                          const Color(
                                                              0xffacbada)
                                                        ][segments[idx]]))
                                              ]
                                            ]),
                                          );
                                        }),
                                        const SizedBox(height: 10),
                                        Wrap(
                                            spacing: 14,
                                            runSpacing: 4,
                                            children: [
                                              for (final (dot, label) in [
                                                (
                                                  AppColors.absentDark,
                                                  '${counts[1]} below goal'
                                                ),
                                                (
                                                  const Color(0xffacbada),
                                                  '${counts[3]} unmarked'
                                                ),
                                              ])
                                                Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Container(
                                                          width: 8,
                                                          height: 8,
                                                          decoration:
                                                              BoxDecoration(
                                                                  color: dot,
                                                                  shape: BoxShape
                                                                      .circle)),
                                                      const SizedBox(width: 6),
                                                      Text(label,
                                                          style: const TextStyle(
                                                              fontSize: 13,
                                                              color: Color(
                                                                  0xffe4ecff)))
                                                    ])
                                            ])
                                      ]))),
                          const SizedBox(height: 16),
                          TextField(
                              controller: search,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                  prefixIcon: const Icon(Icons.search_rounded),
                                  hintText: 'Search subject or faculty',
                                  suffixIcon: search.text.isEmpty
                                      ? null
                                      : IconButton(
                                          tooltip: 'Clear search',
                                          onPressed: () =>
                                              setState(search.clear),
                                          icon: const Icon(Icons.close)))),
                          const SizedBox(height: 10),
                          Wrap(spacing: 6, runSpacing: 3, children: [
                            for (int i = 0; i < 4; i++)
                              ChoiceChip(
                                  showCheckmark: false,
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 3),
                                  labelPadding:
                                      const EdgeInsets.symmetric(horizontal: 6),
                                  label: Text('${labels[i]}  ${counts[i]}',
                                      style: const TextStyle(
                                          fontFamily: 'PlusJakartaSans',
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700)),
                                  selected: filter == i,
                                  onSelected: (_) => setState(() => filter = i))
                          ]),
                          if (filtered.isEmpty)
                            Center(
                                child: TextButton(
                                    onPressed: () => setState(() {
                                          search.clear();
                                          filter = 0;
                                        }),
                                    child: const Text(
                                        'No matches · Reset filters')))
                        ]))),
            SliverList.builder(
                itemCount: filtered.length + (ads ? 1 : 0),
                itemBuilder: (context, index) {
                  if (ads && index == 2) return const NativeAdWidget();
                  final e = filtered[ads && index > 2 ? index - 1 : index];
                  return Padding(
                      key: ValueKey(e.subject.id),
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: SubjectCard(
                          subject: e.subject,
                          summary: e.stats,
                          onOpen: () => context.go(
                              '${AppRoutes.subjects}/detail/${e.subject.id}')));
                })
          ],
          if (widget.showBanner)
            const SliverToBoxAdapter(child: BannerAdWidget()),
          const SliverToBoxAdapter(child: SizedBox(height: 32))
        ]);
  }
}
