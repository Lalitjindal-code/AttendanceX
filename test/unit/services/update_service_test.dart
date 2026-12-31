import 'package:attendify/services/update_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Updates compare numeric releases and reject malformed versions', () {
    expect(UpdateService.isNewerVersion('1.10.0+5', '1.9.1'), isTrue);
    expect(UpdateService.isNewerVersion('1.9.1+6', '1.9.1+5'), isTrue);
    expect(UpdateService.isNewerVersion('1.9.1+5', '1.9.1+6'), isFalse);
    for (final remote in ['1.9.1.0', '1.8.9', '2../bad', '']) {
      expect(UpdateService.isNewerVersion(remote, '1.9.1'), isFalse);
    }
  });
  test('Update links require HTTPS without embedded credentials', () {
    expect(
      UpdateService.validUpdateUrl(
        'https://github.com/Lalitjindal-code/AttendanceX/releases/download/v1.2.0/app.apk',
      ),
      isTrue,
    );
    expect(
      UpdateService.validUpdateUrl('https://example.com/app.apk'),
      isFalse,
    );
    expect(
      UpdateService.validUpdateUrl('https://github.com.evil.example/app.apk'),
      isFalse,
    );
    for (final url in [
      '',
      'https:///file',
      'http://example.com',
      'file:///file',
      'https://user@example.com',
    ]) {
      expect(UpdateService.validUpdateUrl(url), isFalse);
    }
  });
  test('Update redirects must stay on allowlisted GitHub hosts', () {
    final current = Uri.parse(
      'https://github.com/Lalitjindal-code/Attendify/releases/download/v1.2.0/app.apk',
    );
    expect(
      UpdateService.resolveUpdateRedirect(
        current,
        'https://release-assets.githubusercontent.com/github-production-release-asset/app.apk?sig=abc',
      )?.host,
      'release-assets.githubusercontent.com',
    );
    expect(
      UpdateService.resolveUpdateRedirect(
        current,
        'https://evil.example/app.apk',
      ),
      isNull,
    );
    expect(
      UpdateService.resolveUpdateRedirect(current, '//evil.example/app.apk'),
      isNull,
    );
    expect(
      UpdateService.resolveUpdateRedirect(
        current,
        'http://objects.githubusercontent.com/app.apk',
      ),
      isNull,
    );
    expect(UpdateService.resolveUpdateRedirect(current, null), isNull);
    expect(UpdateService.resolveUpdateRedirect(current, '  '), isNull);
  });
  test('Update content type must look like an APK', () {
    expect(
      UpdateService.acceptableApkContentType(
        'application/vnd.android.package-archive',
      ),
      isTrue,
    );
    expect(
      UpdateService.acceptableApkContentType('application/octet-stream'),
      isTrue,
    );
    expect(UpdateService.acceptableApkContentType(null), isTrue);
    expect(UpdateService.acceptableApkContentType('text/html'), isFalse);
    expect(
      UpdateService.acceptableApkContentType('application/json; charset=utf-8'),
      isFalse,
    );
  });

  test('APK magic bytes are required', () {
    expect(UpdateService.hasApkMagic([0x50, 0x4B, 0x03, 0x04, 1]), isTrue);
    expect(UpdateService.hasApkMagic([0x3C, 0x68, 0x74, 0x6D]), isFalse);
    expect(UpdateService.hasApkMagic([0x50, 0x4B]), isFalse);
  });
}
