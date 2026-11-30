import 'package:flutter_test/flutter_test.dart';
import 'package:oryvex_shared/src/core/changelog_service.dart';

void main() {
  test('parseChangelogTxt parses versions, dates, and change kinds', () {
    const sample = '''
# Comment
[v1.1.41] 2026-11-20
+ Added live Changelogs
* Improved notice animations
- Fixed stale CDN cache

[v1.1.40] 2026-11-19
+ قابلیت جدید اضافه شد
''';

    final releases = parseChangelogTxt(sample);
    expect(releases.length, 2);

    expect(releases[0].version, 'v1.1.41');
    expect(releases[0].date, '2026-11-20');
    expect(releases[0].items.length, 3);
    expect(releases[0].items[0].kind, ChangelogItemKind.added);
    expect(releases[0].items[1].kind, ChangelogItemKind.improved);
    expect(releases[0].items[2].kind, ChangelogItemKind.fixed);

    expect(releases[1].version, 'v1.1.40');
    expect(releases[1].items[0].text, 'قابلیت جدید اضافه شد');
  });
}
