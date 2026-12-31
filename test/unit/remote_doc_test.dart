import 'package:attendify/core/utils/remote_doc.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('malformed remote fields degrade to defaults', () {
    final data = <String, dynamic>{
      'name': 42,
      'isChatClosed': 'yes',
      'createdAt': 'yesterday',
      'messages': 'none',
    };
    expect(remoteString(data, 'name', 'Anonymous'), 'Anonymous');
    expect(remoteBool(data, 'isChatClosed'), isFalse);
    expect(remoteDate(data, 'createdAt'), isNull);
    expect(remoteList(data, 'messages'), isEmpty);
  });

  test('valid remote fields pass through', () {
    final when = DateTime(2026, 12, 31);
    final data = <String, dynamic>{
      'name': 'Lalit',
      'isChatClosed': true,
      'createdAt': Timestamp.fromDate(when),
      'messages': [1, 2],
    };
    expect(remoteString(data, 'name'), 'Lalit');
    expect(remoteBool(data, 'isChatClosed'), isTrue);
    expect(remoteDate(data, 'createdAt'), when);
    expect(remoteList(data, 'messages'), [1, 2]);
  });
}
