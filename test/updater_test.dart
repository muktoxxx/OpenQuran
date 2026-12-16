import 'package:flutter_test/flutter_test.dart';
import 'package:open_quran_habit/updater.dart';

void main() {
  test('parses latest release APK asset', () {
    final info = parseLatestRelease({
      'tag_name': 'v1.0.9',
      'body': 'Notes',
      'assets': [
        {'name': 'source.zip', 'browser_download_url': 'https://x/z', 'size': 1},
        {
          'name': 'openquran-v1.0.9.apk',
          'browser_download_url': 'https://github.com/a/b.apk',
          'size': 123,
        },
      ],
    });
    expect(info?.version, '1.0.9');
    expect(info?.apkSize, 123);
  });

  test('no APK asset returns null', () {
    expect(parseLatestRelease({'tag_name': 'v1.0.9', 'assets': []}), isNull);
  });

  test('version compare', () {
    expect(compareVersions('1.0.9', '1.0.8'), greaterThan(0));
    expect(compareVersions('1.0.8', '1.0.8'), 0);
    expect(compareVersions('1.0.8', '1.1.0'), lessThan(0));
  });
}
