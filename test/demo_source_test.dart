import 'package:bizcore_employee/data/demo_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the sample trip is two days long on any day of the year', () async {
    for (var n = 0; n < 366; n++) {
      final today = DateTime(2026, 12, 1 + n, 10);
      final titles = [for (final r in await DemoSource(now: () => today).requests()) r.title];
      expect(titles, containsAll(['Annual leave, 2 days', 'Sick leave, 1 day']), reason: '$today');
    }
  });
}
