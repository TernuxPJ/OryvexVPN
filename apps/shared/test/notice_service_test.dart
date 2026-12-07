import 'dart:ui' show TextDirection;

import 'package:flutter_test/flutter_test.dart';
import 'package:oryvex_shared/src/core/notice_service.dart';
import 'package:oryvex_shared/src/core/text_direction_util.dart';

void main() {
  test('parseNoticeTxt parses single and multiple numbered entries', () {
    const sample = '''
# Comment line ignored
1.
Server Upgrade : WireGuard gateways were upgraded for lower latency.

2.
Fox Relay : New Cloudflare relay templates are ready.

3.
Direct Inline : Works with single-line numbered format too.
''';

    final entries = parseNoticeTxt('info', sample);
    expect(entries.length, 3);

    expect(entries[0].type, 'info');
    expect(entries[0].number, 1);
    expect(entries[0].title, 'Server Upgrade');
    expect(entries[0].description, 'WireGuard gateways were upgraded for lower latency.');

    expect(entries[1].number, 2);
    expect(entries[1].title, 'Fox Relay');
    expect(entries[1].description, 'New Cloudflare relay templates are ready.');

    expect(entries[2].number, 3);
    expect(entries[2].title, 'Direct Inline');
    expect(entries[2].description, 'Works with single-line numbered format too.');
  });

  test('parseNoticeTxt handles Persian RTL notices cleanly', () {
    const persian = '''
1.
نسخه جدید منتشر شد : نسخه ویندوز و اندروید با سرعت بیشتر آماده دانلود است.
''';
    final entries = parseNoticeTxt('success', persian);
    expect(entries.length, 1);
    expect(entries[0].title, 'نسخه جدید منتشر شد');
    expect(entries[0].description, 'نسخه ویندوز و اندروید با سرعت بیشتر آماده دانلود است.');
    expect(isRtlText(entries[0].title), isTrue);
    expect(textDirectionFor(entries[0].description), TextDirection.rtl);
    expect(textDirectionFor('English notice'), TextDirection.ltr);
  });

  test('parseNoticeTxt returns empty list for comments-only file', () {
    const empty = '''
# No active warnings right now
# 1.
# Title : Description
''';
    expect(parseNoticeTxt('warn', empty), isEmpty);
  });
}
