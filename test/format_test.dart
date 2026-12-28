import 'package:bizcore_employee/data/models.dart';
import 'package:bizcore_employee/format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('money', () {
    expect(money(48250, 'THB'), '฿48,250.00');
    expect(money(-3.5, 'USD'), r'-$3.50');
  });

  test('days', () {
    DateTime d(int y, int m, int day) => DateTime(y, m, day);
    expect(days(d(2027, 1, 12), null), '12 Jan 2027');
    expect(days(d(2027, 1, 12), d(2027, 1, 12)), '12 Jan 2027');
    expect(days(d(2027, 1, 12), d(2027, 1, 14)), '12–14 Jan 2027');
    expect(days(d(2027, 1, 30), d(2027, 2, 2)), '30 Jan – 2 Feb 2027');
    expect(days(d(2026, 12, 30), d(2027, 1, 2)), '30 Dec 2026 – 2 Jan 2027');
  });

  test('how long ago', () {
    final now = DateTime(2027, 1, 12, 9);
    expect(ago(now, now), 'Just now');
    expect(ago(DateTime(2027, 1, 12, 8, 20), now), '40 min ago');
    expect(ago(DateTime(2027, 1, 12, 7), now), '2 hours ago');
    expect(ago(DateTime(2027, 1, 11, 23), now), 'Yesterday');
    expect(ago(DateTime(2027, 1, 8), now), '4 days ago');
    expect(ago(DateTime(2026, 12, 1), now), '1 Dec 2026');
  });

  test('hours and days of leave', () {
    expect(duration(45), '45 min');
    expect(duration(480), '8 h');
    expect(duration(485), '8 h 05 min');
    expect(dayCount(1), '1 day');
    expect(dayCount(7.5), '7.5 days');
  });

  test('facts', () {
    expect(fact(const Fact('Total', 5, FactType.money), 'THB'), '฿5.00');
    expect(fact(const Fact('Day', '2027-01-12', FactType.date), 'THB'), '12 Jan 2027');
    expect(fact(const Fact('Note', 'Hello'), 'THB'), 'Hello');
  });
}
