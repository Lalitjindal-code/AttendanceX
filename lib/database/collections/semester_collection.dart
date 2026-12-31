import 'package:isar_community/isar.dart';
import '../../core/utils/map_coercion.dart';

part 'semester_collection.g.dart';

@collection
class Semester {
  Semester();

  Id id = Isar.autoIncrement;

  @Index()
  int profileId = 0;

  late String name;

  /// Stored as normalized local calendar date (year, month, day)
  late DateTime startDate;

  /// Stored as normalized local calendar date (year, month, day)
  DateTime? endDate;

  String? description;

  DateTime createdAt = DateTime.now();
  DateTime updatedAt = DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'profileId': profileId,
      'name': name,
      'startDate': startDate.millisecondsSinceEpoch,
      'endDate': endDate?.millisecondsSinceEpoch,
      'description': description,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
    };
  }

  factory Semester.fromMap(Map<String, dynamic> map) {
    return Semester()
      ..id = mapInt(map, 'id', Isar.autoIncrement)
      ..profileId = mapInt(map, 'profileId', 0)
      ..name = mapString(map, 'name', 'Unknown')
      ..startDate = mapEpoch(map, 'startDate')
      ..endDate = mapEpochOrNull(map, 'endDate')
      ..description = mapStringOrNull(map, 'description')
      ..createdAt = mapEpoch(map, 'createdAt')
      ..updatedAt = mapEpoch(map, 'updatedAt');
  }
}
