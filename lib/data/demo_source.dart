import 'dart:convert';
import 'dart:typed_data';

import 'employee_source.dart';
import 'models.dart';

/// A made-up employee, to try the app without a BizCore. Nothing leaves the
/// phone, and everything starts over when the app does.
class DemoSource implements EmployeeSource {
  DemoSource({this.delay = Duration.zero, DateTime Function()? now}) : _now = now ?? DateTime.now {
    _requests.addAll([
      _leave(
        1,
        _annual,
        _workDay(9),
        _nextWorkDay(_workDay(9)),
        'Family trip to Chiang Mai',
        RequestStatus.waiting,
        -1,
      ),
      _overtime(2, _workDay(-3), '18:00', '21:00', 'January sale packing', RequestStatus.approved, -4),
      _claim(3, _packingTrip, RequestStatus.waiting, -2, 'EC-0042'),
      _purchase(
        4,
        'Labels are running out',
        const [PurchaseLine(Product(12, 'Shipping labels, 500 pcs', 'LBL-500'), 6)],
        null,
        RequestStatus.ordered,
        -8,
      ),
      _claim(5, _clientLunch, RequestStatus.rejected, -12, 'EC-0038', note: 'Please add the receipt from the café.'),
      _overtime(
        7,
        _workDay(-2),
        '18:00',
        '20:00',
        'Stock count',
        RequestStatus.draft,
        -2,
        note: 'The count ended at 21:00. Please change the time.',
      ),
      _leave(6, _sick, _workDay(-15), _workDay(-15), 'Fever', RequestStatus.approved, -15),
    ]);
  }

  final Duration delay;
  final DateTime Function() _now;
  final _requests = <_DemoRequest>[];
  int _nextId = 100;
  String? _in = '08:52';
  String? _out;

  static const _annual = LeaveType(id: 1, name: 'Annual leave', description: 'Paid holiday');
  static const _sick = LeaveType(
    id: 2,
    name: 'Sick leave',
    description: 'A medical certificate is needed from 3 days',
    documentFromDays: 3,
  );
  static const _personal = LeaveType(id: 3, name: 'Personal leave', description: 'For things only you can do');
  static const _unpaid = LeaveType(id: 4, name: 'Unpaid leave');

  static const _categories = [
    Choice('travel', 'Travel'),
    Choice('lodging', 'Hotels'),
    Choice('fuel', 'Fuel'),
    Choice('meals', 'Meals'),
    Choice('entertainment', 'Entertaining customers'),
    Choice('supplies', 'Office supplies'),
    Choice('other', 'Something else'),
  ];

  static const _products = [
    Product(11, 'Packing box, large', 'BOX-L'),
    Product(12, 'Shipping labels, 500 pcs', 'LBL-500'),
    Product(13, 'Bubble wrap, 100 m', 'WRP-100'),
    Product(14, 'Packing tape, clear', 'TAPE-C'),
    Product(15, 'Thermal printer paper', 'PPR-T'),
    Product(16, 'Work gloves, medium', 'GLV-M'),
  ];

  DateTime get _today {
    final n = _now();
    return DateTime(n.year, n.month, n.day);
  }

  DateTime _day(int offset) => DateTime(_today.year, _today.month, _today.day + offset);

  static bool _weekend(DateTime d) => d.weekday > 5;

  bool _dayOff(DateTime d) => _weekend(d) || _holidays.any((h) => h.date == d);

  /// The day [offset] days away, moved on past weekends and holidays.
  DateTime _workDay(int offset) {
    var d = _day(offset);
    while (_dayOff(d)) {
      d = DateTime(d.year, d.month, d.day + (offset < 0 ? -1 : 1));
    }
    return d;
  }

  DateTime _nextWorkDay(DateTime after) {
    var d = after;
    do {
      d = DateTime(d.year, d.month, d.day + 1);
    } while (_dayOff(d));
    return d;
  }

  ClaimDraft get _packingTrip => ClaimDraft(
    title: 'Trip to see Paper Co',
    receipts: [
      Receipt(date: _day(-4), category: 'travel', description: 'Taxi to the factory and back', amount: 640),
      Receipt(
        date: _day(-4),
        category: 'lodging',
        description: 'One night in Rayong',
        amount: 1284,
        vat: 84,
        vendorName: 'Rayong City Hotel',
        vendorTaxId: '0105551234567',
        taxInvoiceNo: 'INV-2201',
      ),
    ],
    files: const [ClaimFile(901, 'taxi.png', 'image/png'), ClaimFile(902, 'hotel.png', 'image/png')],
  );

  ClaimDraft get _clientLunch => ClaimDraft(
    title: 'Lunch with Siam Home',
    receipts: [Receipt(date: _day(-13), category: 'entertainment', description: 'Lunch for four', amount: 1850)],
  );

  LeaveOptions get _leaveOptions => LeaveOptions(
    types: const [_annual, _sick, _personal, _unpaid],
    workDays: const {1, 2, 3, 4, 5},
    holidays: {for (final h in _holidays) isoDay(h.date)},
  );

  List<Holiday> get _holidays {
    final all = [
      for (final y in [_today.year, _today.year + 1]) ...[
        Holiday(DateTime(y), 'New Year’s Day'),
        Holiday(DateTime(y, 4, 6), 'Chakri Day'),
        Holiday(DateTime(y, 4, 13), 'Songkran'),
        Holiday(DateTime(y, 5), 'Labour Day'),
        Holiday(DateTime(y, 7, 28), 'King’s Birthday'),
        Holiday(DateTime(y, 8, 12), 'Mother’s Day'),
        Holiday(DateTime(y, 10, 23), 'Chulalongkorn Day'),
        Holiday(DateTime(y, 12, 5), 'Father’s Day'),
        Holiday(DateTime(y, 12, 31), 'New Year’s Eve'),
      ],
    ];
    return all.where((h) => !h.date.isBefore(_today)).toList();
  }

  Future<T> _answer<T>(T Function() value) async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    return value();
  }

  String get _time {
    final n = _now();
    return '${'${n.hour}'.padLeft(2, '0')}:${'${n.minute}'.padLeft(2, '0')}';
  }

  ClockState get _clock => ClockState(
    allowed: true,
    date: _today,
    clockIn: _in,
    clockOut: _out,
    schedule: Schedule(name: 'Office hours', start: '09:00', end: '18:00', workDay: !_weekend(_today)),
  );

  @override
  Future<Home> home() => _answer(
    () => Home(
      name: 'Niran Chaiyo',
      firstName: 'Niran',
      email: 'niran@example.com',
      jobTitle: 'Employee',
      company: 'Baan Home Goods',
      currency: 'THB',
      today: _today,
      employee: Employee(
        code: 'EMP-0017',
        position: 'Warehouse Coordinator',
        department: 'Operations',
        manager: 'Malee Suksan',
        hireDate: DateTime(_today.year - 3, 3),
      ),
      clock: _clock,
      leave: _leaveOptions,
      holidays: _holidays.take(3).toList(),
      claims: const ClaimOptions(
        vatRate: 7,
        categories: _categories,
        maxLines: 50,
        files: true,
        maxFiles: 20,
        maxFileBytes: 4 * 1024 * 1024,
      ),
      purchases: const PurchaseOptions([Warehouse(1, 'Bangkok warehouse'), Warehouse(2, 'Chiang Mai shop')], 1),
    ),
  );

  @override
  Future<ClockState> clock({required bool clockIn}) => _answer(() {
    clockIn ? _in = _time : _out = _time;
    return _clock;
  });

  // ── Requests ──────────────────────────────────────────────────────────────

  @override
  Future<List<MyRequest>> requests() =>
      _answer(() => [for (final r in _requests) r.request]..sort((a, b) => b.requestedAt!.compareTo(a.requestedAt!)));

  _DemoRequest _find(String kind, int id) =>
      _requests.where((r) => r.request.kind == kind && r.request.id == id).firstOrNull ??
      (throw const EmployeeException('No such request.'));

  @override
  Future<RequestDetail> request(String kind, int id) => _answer(() {
    final r = _find(kind, id);
    final status = r.request.status;
    final waiting = status == RequestStatus.waiting;
    return RequestDetail(
      request: r.request,
      facts: r.facts,
      linesTitle: kind == 'expense_claim' ? 'Receipts' : 'Products',
      lines: r.lines,
      files: [
        for (final f in r.claim?.files ?? const <ClaimFile>[])
          RequestFile(name: f.name, contentType: f.contentType, path: '/${f.id}', size: 184000),
      ],
      decisionNote: r.note,
      form: r.form,
      actions: switch (kind) {
        'expense_claim' => [
          if (status == RequestStatus.draft) const RequestAction('send', 'Send for approval'),
          if (status == RequestStatus.draft || status == RequestStatus.rejected) ...const [
            RequestAction('edit', 'Change'),
            RequestAction('delete', 'Delete', danger: true),
          ],
          if (waiting) const RequestAction('take_back', 'Take back to change'),
        ],
        'requisition' when waiting => const [
          RequestAction('cancel', 'Cancel request', note: NoteRule.required, danger: true),
        ],
        'overtime' when status == RequestStatus.draft => const [
          RequestAction('change', 'Change'),
          RequestAction('send', 'Send again'),
          RequestAction('cancel', 'Cancel overtime', danger: true),
        ],
        'leave' when waiting => const [RequestAction('cancel', 'Cancel leave', danger: true)],
        'overtime' when waiting => const [RequestAction('cancel', 'Cancel overtime', danger: true)],
        _ => const [],
      },
    );
  });

  @override
  Future<void> act(String kind, int id, String action, {String? note}) => _answer(() {
    final r = _find(kind, id);
    if (action == 'delete') {
      _requests.remove(r);
      return;
    }
    final status = switch (action) {
      'send' => RequestStatus.waiting,
      'take_back' => RequestStatus.draft,
      _ => RequestStatus.cancelled,
    };
    _requests[_requests.indexOf(r)] = r.withStatus(status);
  });

  @override
  Future<Uint8List> file(RequestFile file) => _answer(() => base64Decode(_picture));

  static const _labels = {
    RequestStatus.draft: 'Not sent',
    RequestStatus.waiting: 'Waiting',
    RequestStatus.approved: 'Approved',
    RequestStatus.rejected: 'Rejected',
    RequestStatus.cancelled: 'Cancelled',
    RequestStatus.paid: 'Paid back',
    RequestStatus.ordered: 'Ordered',
  };

  DateTime _asked(int days) => days == 0 ? _now() : _now().add(Duration(days: days));

  static String _days(double n) => '${n == n.roundToDouble() ? n.round() : n} ${n == 1 ? 'day' : 'days'}';

  _DemoRequest _leave(
    int id,
    LeaveType type,
    DateTime from,
    DateTime to,
    String? reason,
    RequestStatus status,
    int asked, {
    bool half = false,
  }) {
    final n = _leaveOptions.count(type, from, to, half: half);
    return _DemoRequest(
      MyRequest(
        kind: 'leave',
        kindLabel: 'Leave',
        id: id,
        title: '${type.name}, ${_days(n)}',
        subtitle: reason,
        status: status,
        statusLabel: _labels[status]!,
        from: from,
        to: to,
        requestedAt: _asked(asked),
      ),
      facts: [Fact('Type', type.name), Fact('Length', _days(n)), if (reason != null) Fact('Reason', reason)],
      leaveType: type,
      leaveDays: n,
    );
  }

  _DemoRequest _overtime(
    int id,
    DateTime date,
    String start,
    String end,
    String? reason,
    RequestStatus status,
    int asked, {
    String? note,
  }) {
    int minutes(String t) => int.parse(t.substring(0, 2)) * 60 + int.parse(t.substring(3));
    final hours = ((minutes(end) - minutes(start)) % (24 * 60)) / 60;
    final length = '${hours == hours.roundToDouble() ? hours.round() : hours.toStringAsFixed(1)}';
    return _DemoRequest(
      MyRequest(
        kind: 'overtime',
        kindLabel: 'Overtime',
        id: id,
        title: '$length ${hours == 1 ? 'hour' : 'hours'}, $start–$end',
        subtitle: reason,
        status: status,
        statusLabel: status == RequestStatus.draft ? 'Sent back' : _labels[status]!,
        from: date,
        to: date,
        requestedAt: _asked(asked),
      ),
      facts: [Fact('Time', '$start–$end'), if (reason != null) Fact('Reason', reason)],
      note: note,
      form: {'date': isoDay(date), 'startTime': start, 'endTime': end, 'reason': reason},
    );
  }

  _DemoRequest _claim(int id, ClaimDraft claim, RequestStatus status, int asked, String code, {String? note}) =>
      _DemoRequest(
        MyRequest(
          kind: 'expense_claim',
          kindLabel: 'Expense claim',
          id: id,
          code: code,
          title: claim.title,
          subtitle: claim.receipts.length == 1 ? '1 receipt' : '${claim.receipts.length} receipts',
          amount: claim.total,
          status: status,
          statusLabel: _labels[status]!,
          requestedAt: _asked(asked),
        ),
        lines: [
          for (final r in claim.receipts)
            RequestLine(
              r.description,
              detail: _categories.firstWhere((c) => c.value == r.category).label,
              amount: r.amount,
            ),
        ],
        facts: [if (claim.note != null) Fact('Note', claim.note!)],
        claim: claim,
        note: note,
      );

  _DemoRequest _purchase(
    int id,
    String reason,
    List<PurchaseLine> lines,
    DateTime? neededBy,
    RequestStatus status,
    int asked,
  ) => _DemoRequest(
    MyRequest(
      kind: 'requisition',
      kindLabel: 'Purchase',
      id: id,
      code: 'PR-${'$id'.padLeft(4, '0')}',
      title: reason,
      subtitle: lines.length == 1 ? '1 product' : '${lines.length} products',
      status: status,
      statusLabel: _labels[status]!,
      requestedAt: _asked(asked),
      dueOn: neededBy,
    ),
    lines: [for (final l in lines) RequestLine(l.product.name, detail: '${l.product.sku} · ${l.qty} pcs')],
    facts: [if (neededBy != null) Fact('Needed by', isoDay(neededBy), FactType.date)],
  );

  // ── Time and pay ──────────────────────────────────────────────────────────

  @override
  Future<List<LeaveBalance>> leaveBalances(int year) => _answer(() {
    double sum(LeaveType type, RequestStatus status) => _requests
        .where((r) => r.leaveType == type && r.request.status == status && r.request.from!.year == year)
        .fold(0, (n, r) => n + r.leaveDays);
    LeaveBalance of(LeaveType type, double? days) {
      final used = sum(type, RequestStatus.approved);
      final pending = sum(type, RequestStatus.waiting);
      return LeaveBalance(
        type: type,
        entitled: days,
        used: used,
        pending: pending,
        left: days == null ? null : days - used - pending,
      );
    }

    return [of(_annual, 10), of(_sick, 30), of(_personal, 3), of(_unpaid, null)];
  });

  @override
  Future<List<WorkDay>> attendance(DateTime month) => _answer(() {
    final last = DateTime(month.year, month.month + 1, 0).day;
    bool same(DateTime a, DateTime b) => isoDay(a) == isoDay(b);
    return [
      for (var n = 1; n <= last; n++)
        () {
          final date = DateTime(month.year, month.month, n);
          final holiday = [
            Holiday(DateTime(month.year), 'New Year’s Day'),
            ..._holidays,
          ].where((h) => same(h.date, date)).firstOrNull;
          final leave = _requests
              .where(
                (r) =>
                    r.leaveType != null &&
                    r.request.status == RequestStatus.approved &&
                    !date.isBefore(r.request.from!) &&
                    !date.isAfter(r.request.to!),
              )
              .firstOrNull;
          if (holiday != null) return WorkDay(date: date, status: DayStatus.holiday, holiday: holiday.name);
          if (_weekend(date)) return WorkDay(date: date, status: DayStatus.off);
          if (date.isAfter(_today)) return WorkDay(date: date, status: DayStatus.upcoming);
          if (leave != null) return WorkDay(date: date, status: DayStatus.leave, leave: leave.leaveType!.name);
          if (same(date, _today)) {
            return WorkDay(
              date: date,
              status: _in == null ? DayStatus.notIn : DayStatus.present,
              clockIn: _in,
              clockOut: _out,
            );
          }
          final late = n % 11 == 5;
          return WorkDay(
            date: date,
            status: late ? DayStatus.late : DayStatus.present,
            clockIn: late ? '09:14' : '08:${50 + n % 9}',
            clockOut: '18:${'${n % 7}'.padLeft(2, '0')}',
            workedMinutes: late ? 466 : 480,
            lateMinutes: late ? 14 : 0,
            overtimeHours: same(date, _workDay(-3)) ? 3 : 0,
          );
        }(),
    ];
  });

  DateTime _payMonth(int runId) => DateTime(_today.year, _today.month - runId);

  Payslip _slip(int runId) {
    final month = _payMonth(runId);
    final overtime = runId == 1 ? 1875.0 : 0.0;
    const salary = 25000.0, transport = 1500.0, sso = 875.0, tax = 112.5;
    final gross = salary + transport + overtime;
    return Payslip(
      row: PayslipRow(
        runId: runId,
        month: month,
        payDate: DateTime(month.year, month.month + 1, 0),
        gross: gross,
        deductions: sso + tax,
        net: gross - sso - tax,
        paid: true,
      ),
      name: 'Niran Chaiyo',
      code: 'EMP-0017',
      position: 'Warehouse Coordinator',
      department: 'Operations',
      payType: 'Monthly salary',
      bank: 'Kasikornbank •••• 4821',
      earnings: [
        const PayItem('Salary', salary),
        const PayItem('Transport allowance', transport),
        if (overtime > 0) PayItem('Overtime', overtime),
      ],
      takenOff: const [PayItem('Social Security', sso), PayItem('Income tax', tax)],
      employerSso: sso,
      yearGross: (salary + transport) * month.month + overtime,
      yearTax: tax * month.month,
      yearSso: sso * month.month,
    );
  }

  @override
  Future<List<PayslipRow>> payslips() => _answer(() => [for (var i = 1; i <= 6; i++) _slip(i).row]);

  @override
  Future<Payslip> payslip(int runId) => _answer(() => _slip(runId));

  // ── New requests ──────────────────────────────────────────────────────────

  @override
  Future<void> askLeave({
    int? id,
    required LeaveType type,
    required DateTime from,
    required DateTime to,
    required LeavePart part,
    String? reason,
  }) async {
    if (_leaveOptions.count(type, from, to) == 0) {
      throw const EmployeeException('There are no work days in this leave. Pick other dates.');
    }
    await _answer(
      () => _save(
        _leave(id ?? _nextId++, type, from, to, reason, RequestStatus.waiting, 0, half: part != LeavePart.full),
      ),
    );
  }

  @override
  Future<void> askOvertime({
    int? id,
    required DateTime date,
    required String start,
    required String end,
    String? reason,
  }) => _answer(() => _save(_overtime(id ?? _nextId++, date, start, end, reason, RequestStatus.waiting, 0)));

  /// Adds a request, in place of the one it changes.
  void _save(_DemoRequest r) => _requests
    ..removeWhere((x) => x.request.kind == r.request.kind && x.request.id == r.request.id)
    ..add(r);

  @override
  Future<int> saveClaim(int? id, ClaimDraft claim) => _answer(() {
    final before = id == null ? null : _find('expense_claim', id);
    final saved = _claim(
      id ?? _nextId++,
      ClaimDraft(
        title: claim.title,
        note: claim.note,
        receipts: claim.receipts,
        files: before?.claim?.files ?? const [],
      ),
      RequestStatus.draft,
      0,
      before?.request.code ?? 'EC-0043',
    );
    if (before != null) _requests.remove(before);
    _requests.add(saved);
    return saved.request.id;
  });

  @override
  Future<ClaimDraft> claim(int id) => _answer(() => _find('expense_claim', id).claim!);

  void _setFiles(_DemoRequest r, List<ClaimFile> files) {
    final c = r.claim!;
    _requests[_requests.indexOf(r)] = r.withClaim(
      ClaimDraft(title: c.title, note: c.note, receipts: c.receipts, files: files),
    );
  }

  @override
  Future<void> addClaimFile(int id, String name, Uint8List bytes) => _answer(() {
    final r = _find('expense_claim', id);
    _setFiles(r, [...r.claim!.files, ClaimFile(_nextId++, name, 'image/png', canRemove: true)]);
  });

  @override
  Future<void> removeClaimFile(int fileId) => _answer(() {
    final r = _requests.firstWhere((r) => r.claim?.files.any((f) => f.id == fileId) ?? false);
    _setFiles(r, [
      for (final f in r.claim!.files)
        if (f.id != fileId) f,
    ]);
  });

  @override
  Future<List<Product>> products(String query) => _answer(() {
    final q = query.trim().toLowerCase();
    return [
      for (final p in _products)
        if (p.name.toLowerCase().contains(q) || p.sku.toLowerCase().contains(q)) p,
    ];
  });

  @override
  Future<void> askPurchase({
    required String reason,
    required List<PurchaseLine> lines,
    int? warehouseId,
    DateTime? neededBy,
  }) => _answer(() => _requests.add(_purchase(_nextId++, reason, lines, neededBy, RequestStatus.waiting, 0)));

  /// A small gray picture, standing in for a receipt.
  static const _picture =
      'iVBORw0KGgoAAAANSUhEUgAAADwAAABQCAAAAABgoUmPAAAALElEQVR4nO3LMQEAAAQAMPQvqYkOHJ7tX3bs1eHKsizLsizLsizLsizL8kMeyYkBgU3xYOwAAAAASUVORK5CYII=';
}

class _DemoRequest {
  const _DemoRequest(
    this.request, {
    this.facts = const [],
    this.lines = const [],
    this.claim,
    this.note,
    this.leaveType,
    this.leaveDays = 0,
    this.form,
  });

  final MyRequest request;
  final List<Fact> facts;
  final List<RequestLine> lines;
  final ClaimDraft? claim;
  final String? note;
  final LeaveType? leaveType;
  final double leaveDays;

  /// What the form to change it holds.
  final Json? form;

  _DemoRequest withStatus(RequestStatus status) => _with(
    MyRequest(
      kind: request.kind,
      kindLabel: request.kindLabel,
      id: request.id,
      title: request.title,
      status: status,
      statusLabel: DemoSource._labels[status]!,
      code: request.code,
      subtitle: request.subtitle,
      amount: request.amount,
      from: request.from,
      to: request.to,
      requestedAt: request.requestedAt,
      dueOn: request.dueOn,
    ),
    claim,
  );

  _DemoRequest withClaim(ClaimDraft claim) => _with(request, claim);

  _DemoRequest _with(MyRequest request, ClaimDraft? claim) => _DemoRequest(
    request,
    facts: facts,
    lines: lines,
    claim: claim,
    note: note,
    leaveType: leaveType,
    leaveDays: leaveDays,
    form: form,
  );
}
