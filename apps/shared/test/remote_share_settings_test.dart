import 'package:flutter_test/flutter_test.dart';
import 'package:oryvex_shared/src/core/remote_share_settings.dart';

void main() {
  test('RemoteShareHostSettings autoStopMinutes strictly enforces 5m..11h 45m (no Unlimited)', () {
    expect(RemoteShareHostSettings.minAutoStopMinutes, 5);
    expect(RemoteShareHostSettings.maxAutoStopMinutes, 705);
    expect(RemoteShareHostSettings.autoStopPresets.contains(0), isFalse);

    expect(RemoteShareHostSettings.normalizeAutoStopMinutes(-10), RemoteShareHostSettings.defaultAutoStopMinutes);
    expect(RemoteShareHostSettings.normalizeAutoStopMinutes(0), RemoteShareHostSettings.defaultAutoStopMinutes);
    expect(RemoteShareHostSettings.normalizeAutoStopMinutes(1), 5);
    expect(RemoteShareHostSettings.normalizeAutoStopMinutes(4), 5);
    expect(RemoteShareHostSettings.normalizeAutoStopMinutes(5), 5);
    expect(RemoteShareHostSettings.normalizeAutoStopMinutes(120), 120);
    expect(RemoteShareHostSettings.normalizeAutoStopMinutes(705), 705);
    expect(RemoteShareHostSettings.normalizeAutoStopMinutes(706), 705);
    expect(RemoteShareHostSettings.normalizeAutoStopMinutes(1440), 705);

    expect(RemoteShareHostSettings.formatAutoStopDuration(5), '5m');
    expect(RemoteShareHostSettings.formatAutoStopDuration(120), '2h');
    expect(RemoteShareHostSettings.formatAutoStopDuration(705), '11h 45m');

    final h = const RemoteShareHostSettings().copyWith(autoStopMinutes: 120);
    expect(h.autoStopMinutes, 120);
    final roundTrip = RemoteShareHostSettings.fromJson(h.toJson());
    expect(roundTrip.autoStopMinutes, 120);

    final clampedHigh = RemoteShareHostSettings.fromJson(<String, dynamic>{'autoStopMinutes': 999});
    expect(clampedHigh.autoStopMinutes, 705);
    final clampedLow = RemoteShareHostSettings.fromJson(<String, dynamic>{'autoStopMinutes': 2});
    expect(clampedLow.autoStopMinutes, 5);
  });
}
