import 'package:flutter_test/flutter_test.dart';
import 'package:oryvex_shared/src/core/maintenance_service.dart';

void main() {
  test('parseMaintenanceTxt parses status on with English title and message', () {
    const sample = '''
# Maintenance switch
status: on

Scheduled Maintenance:
We are upgrading servers.
We will be back shortly.
''';
    final state = parseMaintenanceTxt(sample);
    expect(state.enabled, isTrue);
    expect(state.title, 'Scheduled Maintenance');
    expect(state.message, 'We are upgrading servers.\nWe will be back shortly.');
  });

  test('parseMaintenanceTxt parses status off and Persian RTL text', () {
    const sample = '''
status: off
در حال تعمیر:
به‌زودی برمی‌گردیم.
''';
    final state = parseMaintenanceTxt(sample);
    expect(state.enabled, isFalse);
    expect(state.title, 'در حال تعمیر');
    expect(state.message, 'به‌زودی برمی‌گردیم.');
  });
}
