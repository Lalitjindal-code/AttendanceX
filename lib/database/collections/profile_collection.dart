import 'package:isar_community/isar.dart';
import '../../core/enums/gt_mode.dart';
import '../../core/utils/map_coercion.dart';

part 'profile_collection.g.dart';

@collection
class Profile {
  Profile();

  Id id = Isar.autoIncrement;

  late String name;

  bool isDefault = false;

  /// Default attendance goal percentage for this profile.
  double defaultGoalPercentage = 75.0;

  /// Whether medical absences count as present.
  bool medicalCountsAsPresent = true;

  /// How to handle GT (Guest Teacher/Duty) classes.
  @Enumerated(EnumType.name)
  GtMode gtMode = GtMode.exclude;

  /// Global notification toggle.
  bool notificationsEnabled = true;

  /// Toggle for daily summaries.
  bool dailyReminderEnabled = true;

  /// Time for daily summary (HH:mm format).
  String dailyReminderTime = '08:00';

  /// Minutes before a lecture to send a notification.
  int lectureReminderMinutes = 10;

  /// Default notification offsets for tasks (in minutes).
  List<int> defaultTaskReminderOffsets = [60, 1440];

  String? branch;

  String? currentSemester;

  /// True when the profile belongs to a verified/detected `@satiengg.in` email.
  bool isCollegeEmail = false;

  DateTime createdAt = DateTime.now();

  DateTime updatedAt = DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'isDefault': isDefault,
      'defaultGoalPercentage': defaultGoalPercentage,
      'medicalCountsAsPresent': medicalCountsAsPresent,
      'gtMode': gtMode.key,
      'notificationsEnabled': notificationsEnabled,
      'dailyReminderEnabled': dailyReminderEnabled,
      'dailyReminderTime': dailyReminderTime,
      'lectureReminderMinutes': lectureReminderMinutes,
      'defaultTaskReminderOffsets': defaultTaskReminderOffsets,
      'branch': branch,
      'currentSemester': currentSemester,
      'isCollegeEmail': isCollegeEmail,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
    };
  }

  factory Profile.fromMap(Map<String, dynamic> map) {
    return Profile()
      ..id = mapInt(map, 'id', Isar.autoIncrement)
      ..name = mapString(map, 'name', 'Unknown')
      ..isDefault = mapBool(map, 'isDefault', false)
      ..defaultGoalPercentage = mapDouble(map, 'defaultGoalPercentage', 75.0)
      ..medicalCountsAsPresent = mapBool(map, 'medicalCountsAsPresent', true)
      ..gtMode = GtMode.fromKey(mapString(map, 'gtMode', GtMode.exclude.key))
      ..notificationsEnabled = mapBool(map, 'notificationsEnabled', true)
      ..dailyReminderEnabled = mapBool(map, 'dailyReminderEnabled', true)
      ..dailyReminderTime = mapString(map, 'dailyReminderTime', '08:00')
      ..lectureReminderMinutes = mapInt(map, 'lectureReminderMinutes', 10)
      ..defaultTaskReminderOffsets = mapIntList(
        map,
        'defaultTaskReminderOffsets',
        fallback: [60, 1440],
      )
      ..branch = mapStringOrNull(map, 'branch')
      ..currentSemester = mapStringOrNull(map, 'currentSemester')
      ..isCollegeEmail = mapBool(map, 'isCollegeEmail', false)
      ..createdAt = mapEpoch(map, 'createdAt')
      ..updatedAt = mapEpoch(map, 'updatedAt');
  }
}
