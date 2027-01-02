import 'dart:convert';
import 'dart:typed_data';

import 'package:bizcore_employee/data/bizcore_client.dart';
import 'package:bizcore_employee/data/cookie_jar.dart';
import 'package:bizcore_employee/data/employee_source.dart';
import 'package:bizcore_employee/data/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final server = Uri.parse('https://bizcore.example.com');

http.Response json(Object body, [int status = 200, Map<String, String> headers = const {}]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: headers);

Matcher fails(String text, {bool signedOut = false}) => throwsA(
  isA<EmployeeException>()
      .having((e) => e.message, 'message', contains(text))
      .having((e) => e.signedOut, 'signedOut', signedOut),
);

void main() {
  late List<http.Request> sent;
  late Map<String, http.Response Function(http.Request)> answers;
  late DateTime now;
  late BizCoreClient client;

  setUp(() {
    sent = [];
    answers = {'/api/auth/get-session': (_) => json({})};
    now = DateTime(2027, 1, 12, 9);
    client = BizCoreClient(
      server: server,
      origin: 'https://bizcore.example.com',
      cookies: CookieJar(),
      now: () => now,
      client: MockClient((r) async {
        sent.add(r);
        return answers[r.url.path]?.call(r) ?? json({'error': 'No such page'}, 404);
      }),
    );
  });

  test('signs in with a code and carries the cookies along', () async {
    answers['/api/auth/sign-in/email'] = (_) =>
        json({'twoFactorRedirect': true}, 200, {'set-cookie': 'bizcore.two_factor=2fa; Max-Age=600; HttpOnly'});
    answers['/api/auth/two-factor/verify-totp'] = (_) => json(
      {'ok': true},
      200,
      {
        'set-cookie':
            'bizcore.session_token=s1; HttpOnly,bizcore.trust_device=t1; Expires=Thu, 11 Feb 2027 09:00:00 GMT',
      },
    );
    expect(await client.signIn('a@b.co', 'secret'), SignInStep.code);
    await client.verifyCode('123 456', remember: true);
    expect(sent.last.headers['cookie'], 'bizcore.two_factor=2fa');
    expect(sent.last.headers['origin'], 'https://bizcore.example.com');
    expect(jsonDecode(sent.last.body), {'code': '123456', 'trustDevice': true});
    expect(client.cookies.hasSession, isTrue);
    expect(client.cookies.header, contains('bizcore.trust_device=t1'));
  });

  test('a longer code is a backup code', () async {
    answers['/api/auth/two-factor/verify-backup-code'] = (_) => json({'ok': true});
    await client.verifyCode('AbCdE-12345', remember: false);
    expect(jsonDecode(sent.single.body), {'code': 'AbCdE-12345', 'trustDevice': false});
  });

  test('says in plain words why signing in failed', () async {
    answers['/api/auth/sign-in/email'] = (_) => json({'message': 'Invalid email or password'}, 401);
    await expectLater(client.signIn('a@b.co', 'x'), fails('email or password is wrong'));
    answers['/api/auth/sign-in/email'] = (_) => json({'message': 'This account is locked for 15 minutes.'}, 429);
    await expectLater(client.signIn('a@b.co', 'x'), fails('locked for 15 minutes'));
  });

  test('clocks in, and reads when from BizCore', () async {
    answers['/api/employee/clock'] = (_) => json({
      'allowed': true,
      'date': '2027-01-12',
      'clockIn': '08:58',
      'clockOut': null,
      'schedule': {'name': 'Office', 'startTime': '09:00', 'endTime': '18:00', 'workDay': true},
    });
    final state = await client.clock(clockIn: true);
    expect(jsonDecode(sent.last.body), {'action': 'in'});
    expect((state.clockIn, state.clockOut, state.schedule.end), ('08:58', null, '18:00'));
  });

  test('opens for someone without an employee record, in a company without Human Resources', () async {
    answers['/api/employee'] = (_) => json({
      'me': {'name': 'A B', 'firstName': 'A', 'email': 'a@b.co', 'jobTitle': 'Owner', 'employee': null},
      'company': {'name': 'C', 'currency': 'THB', 'timeZone': 'Asia/Bangkok'},
      'today': '2027-01-12',
      'clock': null,
      'leave': null,
      'holidays': <Object>[],
      'claims': null,
      'purchases': null,
    });
    final home = await client.home();
    expect((home.isEmployee, home.hasHumanResources, home.claims), (false, false, null));
    expect(home.today, DateTime(2027, 1, 12));
  });

  test('sends leave the way BizCore reads it', () async {
    answers['/api/human-resources/leave/requests'] = (_) => json({'id': 1}, 201);
    await client.askLeave(
      type: const LeaveType(id: 3, name: 'Annual'),
      from: DateTime(2027, 1, 12),
      to: DateTime(2027, 1, 13),
      part: LeavePart.full,
    );
    expect(jsonDecode(sent.last.body), {
      'leaveTypeId': 3,
      'startDate': '2027-01-12',
      'endDate': '2027-01-13',
      'part': 'full',
    });
  });

  test('uploads a photo as a form with the file’s own name', () async {
    answers['/api/attachments'] = (_) => json({'id': 5}, 201);
    await client.addClaimFile(9, 'taxi.jpg', Uint8List.fromList([1, 2, 3]));
    final body = latin1.decode(sent.last.bodyBytes);
    expect(sent.last.headers['content-type'], startsWith('multipart/form-data; boundary='));
    expect(body, allOf(contains('expense_claim'), contains('filename="taxi.jpg"')));
  });

  test('passes on why BizCore refused, field by field, and notices the end of a session', () async {
    answers['/api/human-resources/overtime'] = (_) => json({
      'error': 'Enter the date.',
      'fields': {'date': 'Enter the date.', 'endTime': 'Overtime of more than 12 hours at once isn’t allowed.'},
    }, 400);
    Future<void> ask() => client.askOvertime(date: DateTime(2027, 1, 12), start: '18:00', end: '17:00');
    await expectLater(ask(), fails('Enter the date.'));
    await expectLater(ask(), throwsA(isA<EmployeeException>().having((e) => e.full, 'full', contains('12 hours'))));
    answers['/api/employee/requests'] = (_) => json({'error': 'Sign in'}, 401);
    await expectLater(client.requests(), fails('signed out', signedOut: true));
    answers['/api/employee/requests'] = (_) => json({'error': 'column "x" does not exist'}, 500);
    await expectLater(client.requests(), fails('BizCore had a problem (500)'));
  });

  test('keeps the session awake every 4 minutes of use, not on every request', () async {
    answers['/api/employee/requests'] = (_) => json({'items': <Object>[]});
    int refreshes() => sent.where((r) => r.url.path == '/api/auth/get-session').length;
    await client.requests();
    await client.requests();
    expect(refreshes(), 1);
    now = now.add(const Duration(minutes: 5));
    await client.requests();
    expect(refreshes(), 2);
  });

  test('never carries the session to another address', () async {
    const file = RequestFile(name: 'x', contentType: 'image/png', path: 'https://evil.example/x');
    await expectLater(client.file(file), fails('isn’t kept in BizCore'));
    await expectLater(
      client.file(const RequestFile(name: 'x', contentType: 'image/png', path: '//evil.example/x')),
      fails('isn’t kept in BizCore'),
    );
    expect(sent.where((r) => r.url.host != 'bizcore.example.com'), isEmpty);
  });

  test('finds BizCore, or says what is wrong with the address', () async {
    Future<String> find(http.Response res) => BizCoreClient.findServer(server, client: MockClient((_) async => res));
    expect(await find(json({'app': 'BizCore', 'address': 'https://b.co', 'employee': 1})), 'https://b.co');
    await expectLater(find(json({'app': 'BizCore', 'address': 'https://b.co', 'employee': 2})), fails('newer version'));
    await expectLater(find(json({'app': 'BizCore', 'address': 'https://b.co', 'approvals': 1})), fails('too old'));
    await expectLater(find(http.Response('<html>', 401)), fails('another sign-in wall'));
    await expectLater(find(http.Response('<html>', 200)), fails('no BizCore'));
    await expectLater(
      BizCoreClient.findServer(server, client: MockClient((_) => throw http.ClientException('offline'))),
      fails('Can’t reach BizCore'),
    );
  });

  test('reads a kind, a status and an action it does not know yet', () {
    final d = RequestDetail.fromJson({
      'kind': 'training',
      'kindLabel': 'Training',
      'id': 1,
      'title': 'Forklift course',
      'status': 'paused',
      'statusLabel': 'Paused',
      'facts': [
        {'label': 'Total', 'value': 5, 'type': 'percent'},
      ],
      'actions': [
        {'id': 'cancel', 'label': 'Cancel', 'note': 'maybe', 'danger': true},
      ],
    });
    expect(d.request.statusLabel, 'Paused');
    expect(d.facts.single.type, FactType.text);
    expect(d.actions.single.note, NoteRule.none);
  });

  test('counts leave as BizCore does', () {
    const options = LeaveOptions(types: [], workDays: {1, 2, 3, 4, 5}, holidays: {'2027-01-01'});
    const annual = LeaveType(id: 1, name: 'Annual');
    const maternity = LeaveType(id: 2, name: 'Maternity', calendarDays: true);
    // Thursday 31 December to Monday 4 January, with a holiday and a weekend.
    final (from, to) = (DateTime(2026, 12, 31), DateTime(2027, 1, 4));
    expect(options.count(annual, from, to), 2);
    expect(options.count(maternity, from, to), 5);
    expect(options.count(annual, from, from, half: true), 0.5);
    expect(options.count(annual, DateTime(2027, 1, 2), DateTime(2027, 1, 3)), 0);
  });

  test('a sent-back request brings what to change, and the change goes to the same request', () async {
    final request = {
      'id': 9,
      'kind': 'overtime',
      'kindLabel': 'Overtime',
      'title': '2 hours',
      'status': 'draft',
      'statusLabel': 'Draft',
      'requestedAt': '2027-01-11T09:00:00Z',
      'actions': [
        {'id': 'cancel', 'label': 'Cancel overtime'},
      ],
    };
    answers['/api/employee/requests/overtime/9'] = (_) => json(request);

    // A BizCore without it still shows the rest.
    final plain = await client.request('overtime', 9);
    expect(plain.actions.map((a) => a.id), ['cancel']);

    answers['/api/approvals/mine/overtime/9'] = (_) => json({
      'statusLabel': 'Sent back',
      'decisionNote': 'It was until 21:00',
      'form': {'date': '2027-01-10', 'startTime': '18:00', 'endTime': '20:00', 'reason': null},
    });
    final back = await client.request('overtime', 9);
    expect(back.actions.map((a) => a.id), ['change', 'cancel']);
    expect((back.request.statusLabel, back.decisionNote), ('Sent back', 'It was until 21:00'));
    expect(back.form!['endTime'], '20:00');

    answers['/api/human-resources/overtime/9'] = (_) => json({'ok': true});
    await client.askOvertime(id: 9, date: DateTime(2027, 1, 10), start: '18:00', end: '21:00');
    expect((sent.last.method, sent.last.url.path), ('PUT', '/api/human-resources/overtime/9'));

    answers['/api/human-resources/leave/requests/4'] = (_) => json({'ok': true});
    await client.askLeave(
      id: 4,
      type: const LeaveType(id: 1, name: 'Annual leave'),
      from: DateTime(2027, 1, 10),
      to: DateTime(2027, 1, 10),
      part: LeavePart.full,
    );
    expect((sent.last.method, sent.last.url.path), ('PUT', '/api/human-resources/leave/requests/4'));
  });
}
