import 'dart:typed_data';

import 'models.dart';

/// Where the person's day and requests come from: a real BizCore, or the
/// made-up ones to try the app with.
abstract interface class EmployeeSource {
  Future<Home> home();

  Future<ClockState> clock({required bool clockIn});

  Future<List<MyRequest>> requests();
  Future<RequestDetail> request(String kind, int id);

  /// [action] is one of the ids in [RequestDetail.actions], except edit and change.
  Future<void> act(String kind, int id, String action, {String? note});
  Future<Uint8List> file(RequestFile file);

  Future<List<LeaveBalance>> leaveBalances(int year);
  Future<List<WorkDay>> attendance(DateTime month);

  Future<List<PayslipRow>> payslips();
  Future<Payslip> payslip(int runId);

  /// With [id] it changes a request that was sent back, and sends it again.
  Future<void> askLeave({
    int? id,
    required LeaveType type,
    required DateTime from,
    required DateTime to,
    required LeavePart part,
    String? reason,
  });

  /// Times as "18:00". With [id] it changes a request that was sent back.
  Future<void> askOvertime({
    int? id,
    required DateTime date,
    required String start,
    required String end,
    String? reason,
  });

  /// Saves a new claim, or changes claim [id]. Returns its id.
  Future<int> saveClaim(int? id, ClaimDraft claim);
  Future<ClaimDraft> claim(int id);
  Future<void> addClaimFile(int id, String name, Uint8List bytes);
  Future<void> removeClaimFile(int fileId);

  Future<List<Product>> products(String query);
  Future<void> askPurchase({
    required String reason,
    required List<PurchaseLine> lines,
    int? warehouseId,
    DateTime? neededBy,
  });
}

/// Something went wrong that can be told to the person in [message].
class EmployeeException implements Exception {
  const EmployeeException(this.message, {this.signedOut = false, this.fields = const {}});

  final String message;

  /// The session ended, so the person has to sign in again.
  final bool signedOut;

  /// What is wrong with each field of a form, by BizCore's names for them.
  final Map<String, String> fields;

  /// Everything to tell the person about a form they sent. The message is the
  /// first field's when there are several, or says it better than its field.
  String get full => fields.values.contains(message) ? {message, ...fields.values}.join('\n') : message;

  @override
  String toString() => message;
}
