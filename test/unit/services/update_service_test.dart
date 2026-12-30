import 'package:attendify/services/update_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Updates compare numeric releases and reject malformed versions', () {
    expect(UpdateService.isNewerVersion('1.10.0+5', '1.9.1'), isTrue);
    for (final remote in ['1.9.1+6', '1.9.1.0', '1.8.9', '2../bad', '']) {
      expect(UpdateService.isNewerVersion(remote, '1.9.1'), isFalse);
    }
  });
  test('Update links require HTTPS without embedded credentials', () {
    expect(UpdateService.validUpdateUrl('https://example.com/app.apk'), isTrue);
    for (final url in [
      '',
      'https:///file',
      'http://example.com',
      'file:///file',
      'https://user@example.com'
    ]) {
      expect(UpdateService.validUpdateUrl(url), isFalse);
    }
  });
}
