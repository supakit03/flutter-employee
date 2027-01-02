/// What BizCore answers to this app (src/lib/employee.ts in erp-system, and
/// the pages of Human Resources and Finance a person sees about themselves).
library;

DateTime? _time(Object? v) => v is String ? DateTime.tryParse(v) : null;
double? _number(Object? v) => v is num ? v.toDouble() : null;
double _amount(Object? v) => _number(v) ?? 0;
typedef Json = Map<String, dynamic>;
List<Json> _maps(Object? v) => v is List ? v.cast<Json>() : const [];

/// A day the way BizCore writes it: "2027-01-12".
String isoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

// ── Who and what today ──────────────────────────────────────────────────────

/// The person's record in Human Resources.
class Employee {
  const Employee({required this.code, this.position, this.department, this.manager, this.hireDate});

  factory Employee.fromJson(Json j) => Employee(
    code: j['code'] as String,
    position: j['position'] as String?,
    department: j['department'] as String?,
    manager: j['manager'] as String?,
    hireDate: _time(j['hireDate']),
  );

  final String code;
  final String? position;
  final String? department;
  final String? manager;
  final DateTime? hireDate;
}

class Schedule {
  const Schedule({required this.name, required this.start, required this.end, this.workDay = true});

  factory Schedule.fromJson(Json j) => Schedule(
    name: j['name'] as String,
    start: j['startTime'] as String,
    end: j['endTime'] as String,
    workDay: j['workDay'] != false,
  );

  final String name;
  final String start;
  final String end;

  /// Whether the day asked about is one of its work days.
  final bool workDay;
}

/// The shift the person is in now. Times are the company's, as "08:58".
class ClockState {
  const ClockState({required this.allowed, required this.date, required this.schedule, this.clockIn, this.clockOut});

  factory ClockState.fromJson(Json j) => ClockState(
    allowed: j['allowed'] == true,
    date: DateTime.parse(j['date'] as String),
    clockIn: j['clockIn'] as String?,
    clockOut: j['clockOut'] as String?,
    schedule: Schedule.fromJson(j['schedule'] as Json),
  );

  /// The company lets people clock in on their phone.
  final bool allowed;
  final DateTime date;
  final Schedule schedule;
  final String? clockIn;
  final String? clockOut;
}

class Holiday {
  const Holiday(this.date, this.name);

  final DateTime date;
  final String name;
}

class LeaveType {
  const LeaveType({
    required this.id,
    required this.name,
    this.description,
    this.calendarDays = false,
    this.halfDays = true,
    this.documentFromDays,
  });

  factory LeaveType.fromJson(Json j) => LeaveType(
    id: j['id'] as int,
    name: j['name'] as String,
    description: j['description'] as String?,
    calendarDays: j['countBy'] == 'calendar_days',
    halfDays: j['allowHalfDay'] == true,
    documentFromDays: _number(j['documentFromDays']),
  );

  final int id;
  final String name;
  final String? description;

  /// Weekends and holidays count too, as for maternity leave.
  final bool calendarDays;
  final bool halfDays;
  final double? documentFromDays;
}

class LeaveOptions {
  const LeaveOptions({required this.types, required this.workDays, required this.holidays});

  factory LeaveOptions.fromJson(Json j) => LeaveOptions(
    types: [for (final t in _maps(j['types'])) LeaveType.fromJson(t)],
    workDays: {...(j['workDays'] as List).cast<int>()},
    holidays: {...(j['holidays'] as List).cast<String>()},
  );

  final List<LeaveType> types;

  /// 0 is Sunday.
  final Set<int> workDays;
  final Set<String> holidays;

  /// The days a request takes, counted as BizCore counts them.
  double count(LeaveType type, DateTime from, DateTime to, {bool half = false}) {
    var n = 0;
    for (
      var d = DateTime.utc(from.year, from.month, from.day);
      !d.isAfter(DateTime.utc(to.year, to.month, to.day));
      d = d.add(const Duration(days: 1))
    ) {
      if (type.calendarDays || (workDays.contains(d.weekday % 7) && !holidays.contains(isoDay(d)))) n++;
    }
    return half ? (n > 0 ? 0.5 : 0) : n.toDouble();
  }
}

class Choice {
  const Choice(this.value, this.label);

  final String value;
  final String label;
}

class ClaimOptions {
  const ClaimOptions({
    required this.vatRate,
    required this.categories,
    required this.maxLines,
    required this.files,
    required this.maxFiles,
    required this.maxFileBytes,
  });

  factory ClaimOptions.fromJson(Json j) => ClaimOptions(
    vatRate: _amount(j['vatRate']),
    categories: [for (final c in _maps(j['categories'])) Choice(c['value'] as String, c['label'] as String)],
    maxLines: j['maxLines'] as int,
    files: j['files'] == true,
    maxFiles: j['maxFiles'] as int,
    maxFileBytes: j['maxFileBytes'] as int,
  );

  final double vatRate;
  final List<Choice> categories;
  final int maxLines;

  /// Whether this BizCore can store photos of receipts.
  final bool files;
  final int maxFiles;
  final int maxFileBytes;

  String label(String category) => categories.where((c) => c.value == category).firstOrNull?.label ?? category;
}

class Warehouse {
  const Warehouse(this.id, this.name);

  final int id;
  final String name;
}

class PurchaseOptions {
  const PurchaseOptions(this.warehouses, this.defaultWarehouseId);

  factory PurchaseOptions.fromJson(Json j) => PurchaseOptions([
    for (final w in _maps(j['warehouses'])) Warehouse(w['id'] as int, w['name'] as String),
  ], j['defaultWarehouseId'] as int?);

  final List<Warehouse> warehouses;
  final int? defaultWarehouseId;
}

/// Everything the app needs when it opens. A part is null when the company
/// has its App turned off.
class Home {
  const Home({
    required this.name,
    required this.firstName,
    required this.email,
    required this.jobTitle,
    required this.company,
    required this.currency,
    required this.today,
    this.employee,
    this.clock,
    this.leave,
    this.holidays = const [],
    this.claims,
    this.purchases,
  });

  factory Home.fromJson(Json j) {
    final me = j['me'] as Json;
    final company = j['company'] as Json;
    T? part<T>(Object? v, T Function(Json) read) => v is Json ? read(v) : null;
    return Home(
      name: me['name'] as String,
      firstName: me['firstName'] as String,
      email: me['email'] as String,
      jobTitle: me['jobTitle'] as String? ?? '',
      employee: part(me['employee'], Employee.fromJson),
      company: company['name'] as String,
      currency: company['currency'] as String,
      today: DateTime.parse(j['today'] as String),
      clock: part(j['clock'], ClockState.fromJson),
      leave: part(j['leave'], LeaveOptions.fromJson),
      holidays: [
        for (final h in _maps(j['holidays'])) Holiday(DateTime.parse(h['date'] as String), h['name'] as String),
      ],
      claims: part(j['claims'], ClaimOptions.fromJson),
      purchases: part(j['purchases'], PurchaseOptions.fromJson),
    );
  }

  final String name;
  final String firstName;
  final String email;
  final String jobTitle;
  final String company;
  final String currency;

  /// Today where the company is, whatever the phone's own clock says.
  final DateTime today;
  final Employee? employee;
  final ClockState? clock;
  final LeaveOptions? leave;
  final List<Holiday> holidays;
  final ClaimOptions? claims;
  final PurchaseOptions? purchases;

  bool get hasHumanResources => leave != null;

  /// Leave, attendance and pay need a linked employee record.
  bool get isEmployee => hasHumanResources && employee != null;

  Home withClock(ClockState clock) => Home(
    name: name,
    firstName: firstName,
    email: email,
    jobTitle: jobTitle,
    company: company,
    currency: currency,
    today: today,
    employee: employee,
    clock: clock,
    leave: leave,
    holidays: holidays,
    claims: claims,
    purchases: purchases,
  );
}

// ── Requests ────────────────────────────────────────────────────────────────

enum RequestStatus {
  draft,
  waiting,
  approved,
  rejected,
  cancelled,
  paid,
  ordered;

  static RequestStatus parse(Object? v) => values.firstWhere((s) => s.name == v, orElse: () => cancelled);
}

/// One of the person's own requests.
class MyRequest {
  const MyRequest({
    required this.kind,
    required this.kindLabel,
    required this.id,
    required this.title,
    required this.status,
    required this.statusLabel,
    this.code,
    this.subtitle,
    this.amount,
    this.from,
    this.to,
    this.requestedAt,
    this.dueOn,
  });

  factory MyRequest.fromJson(Json j) => MyRequest(
    kind: j['kind'] as String,
    kindLabel: j['kindLabel'] as String,
    id: j['id'] as int,
    title: j['title'] as String,
    status: RequestStatus.parse(j['status']),
    statusLabel: j['statusLabel'] as String,
    code: j['code'] as String?,
    subtitle: j['subtitle'] as String?,
    amount: _number(j['amount']),
    from: _time(j['from']),
    to: _time(j['to']),
    requestedAt: _time(j['requestedAt']),
    dueOn: _time(j['dueOn']),
  );

  /// leave, overtime, expense_claim, requisition, or one this version doesn't
  /// know yet.
  final String kind;
  final String kindLabel;
  final int id;
  final String title;
  final RequestStatus status;
  final String statusLabel;
  final String? code;
  final String? subtitle;
  final double? amount;

  /// The days it is about, such as the first and last day of leave.
  final DateTime? from;
  final DateTime? to;
  final DateTime? requestedAt;
  final DateTime? dueOn;

  String get key => '$kind/$id';
}

enum FactType { text, date, money }

class Fact {
  const Fact(this.label, this.value, [this.type = FactType.text]);

  factory Fact.fromJson(Json j) => Fact(
    j['label'] as String,
    j['value'] as Object,
    FactType.values.firstWhere((t) => t.name == j['type'], orElse: () => FactType.text),
  );

  final String label;
  final Object value;
  final FactType type;
}

class RequestLine {
  const RequestLine(this.title, {this.detail, this.amount});

  factory RequestLine.fromJson(Json j) =>
      RequestLine(j['title'] as String, detail: j['detail'] as String?, amount: _number(j['amount']));

  final String title;
  final String? detail;
  final double? amount;
}

class RequestFile {
  const RequestFile({required this.name, required this.contentType, required this.path, this.size});

  factory RequestFile.fromJson(Json j) => RequestFile(
    name: j['name'] as String,
    contentType: j['contentType'] as String,
    path: j['path'] as String,
    size: j['size'] as int?,
  );

  final String name;
  final String contentType;
  final String path;
  final int? size;

  bool get isPicture => const {'image/png', 'image/jpeg', 'image/webp', 'image/gif'}.contains(contentType);
}

enum NoteRule { none, optional, required }

/// Something the person may do with their request, as BizCore says.
class RequestAction {
  const RequestAction(this.id, this.label, {this.note = NoteRule.none, this.danger = false});

  factory RequestAction.fromJson(Json j) => RequestAction(
    j['id'] as String,
    j['label'] as String,
    note: NoteRule.values.firstWhere((n) => n.name == j['note'], orElse: () => NoteRule.none),
    danger: j['danger'] == true,
  );

  /// edit, send, take_back, cancel or delete.
  final String id;
  final String label;
  final NoteRule note;

  /// Can't be undone, so the app asks once more.
  final bool danger;
}

class RequestDetail {
  const RequestDetail({
    required this.request,
    this.facts = const [],
    this.linesTitle,
    this.lines = const [],
    this.files = const [],
    this.warnings = const [],
    this.decisionNote,
    this.actions = const [],
    this.form,
  });

  factory RequestDetail.fromJson(Json j) => RequestDetail(
    request: MyRequest.fromJson(j),
    facts: [for (final f in _maps(j['facts'])) Fact.fromJson(f)],
    linesTitle: j['linesTitle'] as String?,
    lines: [for (final l in _maps(j['lines'])) RequestLine.fromJson(l)],
    files: [for (final f in _maps(j['files'])) RequestFile.fromJson(f)],
    warnings: (j['warnings'] as List? ?? const []).cast<String>(),
    decisionNote: j['decisionNote'] as String?,
    actions: [
      if (j['form'] is Json) const RequestAction('change', 'Change'),
      for (final a in _maps(j['actions'])) RequestAction.fromJson(a),
    ],
    form: j['form'] is Json ? j['form'] as Json : null,
  );

  final MyRequest request;
  final List<Fact> facts;
  final String? linesTitle;
  final List<RequestLine> lines;
  final List<RequestFile> files;
  final List<String> warnings;
  final String? decisionNote;
  final List<RequestAction> actions;

  /// What leave or overtime that was sent back holds now, for the "change"
  /// action. By BizCore's names.
  final Json? form;
}

// ── Time ────────────────────────────────────────────────────────────────────

/// What is left of one kind of leave this year. [left] is null without a limit.
class LeaveBalance {
  const LeaveBalance({required this.type, required this.used, required this.pending, this.entitled, this.left});

  final LeaveType type;
  final double? entitled;
  final double used;
  final double pending;
  final double? left;
}

List<LeaveBalance> readLeaveBalances(Json j) {
  final types = {for (final t in _maps(j['types'])) t['id'] as int: LeaveType.fromJson(t)};
  return [
    for (final b in _maps(j['balances']))
      if (types[b['leaveTypeId']] case final type?)
        LeaveBalance(
          type: type,
          entitled: _number(b['entitled']),
          used: _amount(b['used']),
          pending: _amount(b['pending']),
          left: _number(b['left']),
        ),
  ];
}

enum DayStatus {
  present,
  late,
  absent,
  leave,
  holiday,
  off,
  notIn,
  upcoming;

  static DayStatus parse(Object? v) => v == 'not_in' ? notIn : values.firstWhere((s) => s.name == v, orElse: () => off);
}

class WorkDay {
  const WorkDay({
    required this.date,
    required this.status,
    this.clockIn,
    this.clockOut,
    this.note,
    this.workedMinutes = 0,
    this.lateMinutes = 0,
    this.leave,
    this.holiday,
    this.overtimeHours = 0,
  });

  factory WorkDay.fromJson(Json j) => WorkDay(
    date: DateTime.parse(j['date'] as String),
    status: DayStatus.parse(j['status']),
    clockIn: j['clockIn'] as String?,
    clockOut: j['clockOut'] as String?,
    note: j['note'] as String?,
    workedMinutes: _amount(j['workedMinutes']).round(),
    lateMinutes: _amount(j['lateMinutes']).round(),
    leave: j['leave'] as String?,
    holiday: j['holiday'] as String?,
    overtimeHours: _amount(j['overtimeHours']),
  );

  final DateTime date;
  final DayStatus status;
  final String? clockIn;
  final String? clockOut;
  final String? note;
  final int workedMinutes;
  final int lateMinutes;
  final String? leave;
  final String? holiday;
  final double overtimeHours;
}

// ── Pay ─────────────────────────────────────────────────────────────────────

class PayslipRow {
  const PayslipRow({
    required this.runId,
    required this.month,
    required this.gross,
    required this.deductions,
    required this.net,
    required this.paid,
    this.payDate,
  });

  factory PayslipRow.fromJson(Json j) => PayslipRow(
    runId: j['runId'] as int,
    month: _month(j['month']),
    payDate: _time(j['payDate']),
    gross: _amount(j['gross']),
    deductions: _amount(j['deductions']),
    net: _amount(j['net']),
    paid: j['status'] == 'paid',
  );

  final int runId;
  final DateTime month;
  final DateTime? payDate;
  final double gross;
  final double deductions;
  final double net;
  final bool paid;
}

/// "2027-01", or a whole date.
DateTime _month(Object? v) => DateTime.parse((v as String).length == 7 ? '$v-01' : v);

class PayItem {
  const PayItem(this.name, this.amount);

  final String name;
  final double amount;
}

class Payslip {
  const Payslip({
    required this.row,
    required this.name,
    required this.code,
    required this.earnings,
    required this.takenOff,
    this.position,
    this.department,
    this.payType,
    this.bank,
    this.employerSso = 0,
    this.yearGross = 0,
    this.yearTax = 0,
    this.yearSso = 0,
  });

  factory Payslip.fromJson(Json j) {
    final run = j['run'] as Json;
    final year = j['yearToDate'] as Json;
    final items = _maps(j['items']);
    List<PayItem> of(String kind) => [
      for (final i in items)
        if (i['kind'] == kind) PayItem(i['name'] as String, _amount(i['amount'])),
    ];
    return Payslip(
      row: PayslipRow(
        runId: run['id'] as int,
        month: _month(run['month']),
        payDate: _time(run['payDate']),
        gross: _amount(j['gross']),
        deductions: _amount(j['deductions']),
        net: _amount(j['net']),
        paid: run['status'] == 'paid',
      ),
      name: j['name'] as String,
      code: j['code'] as String,
      position: j['position'] as String?,
      department: j['department'] as String?,
      payType: j['payType'] as String?,
      bank: j['bank'] as String?,
      earnings: of('earning'),
      takenOff: of('deduction'),
      employerSso: _amount(j['employerSso']),
      yearGross: _amount(year['gross']),
      yearTax: _amount(year['tax']),
      yearSso: _amount(year['sso']),
    );
  }

  final PayslipRow row;
  final String name;
  final String code;
  final String? position;
  final String? department;
  final String? payType;

  /// The bank and the account's last four digits.
  final String? bank;
  final List<PayItem> earnings;
  final List<PayItem> takenOff;
  final double employerSso;
  final double yearGross;
  final double yearTax;
  final double yearSso;
}

// ── Forms ───────────────────────────────────────────────────────────────────

enum LeavePart { full, am, pm }

/// One receipt on an expense claim. The tax invoice parts are only needed to
/// claim its VAT back.
class Receipt {
  const Receipt({
    required this.date,
    required this.category,
    required this.description,
    required this.amount,
    this.vat = 0,
    this.vendorName,
    this.vendorTaxId,
    this.taxInvoiceNo,
  });

  factory Receipt.fromJson(Json j) => Receipt(
    date: DateTime.parse(j['date'] as String),
    category: j['category'] as String,
    description: j['description'] as String,
    amount: _amount(j['amount']),
    vat: _amount(j['vat']),
    vendorName: j['vendorName'] as String?,
    vendorTaxId: j['vendorTaxId'] as String?,
    taxInvoiceNo: j['taxInvoiceNo'] as String?,
  );

  final DateTime date;
  final String category;
  final String description;
  final double amount;
  final double vat;
  final String? vendorName;
  final String? vendorTaxId;
  final String? taxInvoiceNo;

  Json toJson() => {
    'date': isoDay(date),
    'category': category,
    'description': description,
    'amount': amount,
    'vat': vat,
    'vendorName': vendorName,
    'vendorTaxId': vendorTaxId,
    'taxInvoiceNo': taxInvoiceNo,
  };
}

/// A file already kept on a claim.
class ClaimFile {
  const ClaimFile(this.id, this.name, this.contentType, {this.canRemove = false});

  factory ClaimFile.fromJson(Json j) =>
      ClaimFile(j['id'] as int, j['fileName'] as String, j['contentType'] as String, canRemove: j['canRemove'] == true);

  final int id;
  final String name;
  final String contentType;
  final bool canRemove;
}

/// An expense claim as the person fills it in.
class ClaimDraft {
  const ClaimDraft({this.title = '', this.note, this.receipts = const [], this.files = const []});

  factory ClaimDraft.fromJson(Json j, List<ClaimFile> files) => ClaimDraft(
    title: j['title'] as String,
    note: j['note'] as String?,
    receipts: [for (final l in _maps(j['lines'])) Receipt.fromJson(l)],
    files: files,
  );

  final String title;
  final String? note;
  final List<Receipt> receipts;
  final List<ClaimFile> files;

  double get total => receipts.fold(0, (n, r) => n + r.amount);
}

class Product {
  const Product(this.id, this.name, this.sku);

  final int id;
  final String name;
  final String sku;
}

class PurchaseLine {
  const PurchaseLine(this.product, this.qty);

  final Product product;
  final int qty;
}
