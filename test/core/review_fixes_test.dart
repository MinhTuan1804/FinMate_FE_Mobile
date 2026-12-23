import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finmate/core/database/app_database.dart';
import 'package:finmate/core/database/sync_service.dart';
import 'package:finmate/core/network/api_exceptions.dart';
import 'package:finmate/core/network/token_storage.dart';
import 'package:finmate/features/planning/data/loans_repository.dart';
import 'package:finmate/features/transactions/data/local_transaction_mapper.dart';
import 'package:finmate/features/transactions/data/transaction_repository.dart';
import 'package:finmate/features/transactions/domain/entities/transaction_entity.dart';
import '../fixtures/fixture.dart';

TransactionEntity _tx(String id, {String? categoryId, bool synced = true, int day = 1}) => TransactionEntity(
      id: id,
      amountCents: BigInt.from(1000),
      type: TransactionType.expense,
      categoryId: categoryId,
      description: id,
      date: DateTime.utc(2026, 9, day),
      accountId: 'acc-1',
      isSynced: synced,
      clientRequestId: id,
    );

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  TransactionRepository repo(RouteAdapter a) => TransactionRepository(apiClient: testApiClient(a), database: db);
  final offline = RouteAdapter((o) => throwNetworkDown(o));

  test('mất mạng: trang sau ném lỗi, trang đầu lọc theo danh mục', () async {
    await db.insertLocalTransaction(toCompanion(_tx('a', categoryId: 'food')));
    await db.insertLocalTransaction(toCompanion(_tx('b', categoryId: 'rent')));

    await expectLater(repo(offline).getTransactions(cursor: 'c1'), throwsA(isA<NetworkException>()));
    final page = await repo(offline).getTransactions(categoryId: 'food');
    expect(page.items.map((t) => t.id), ['a']);
  });

  test('trang đầu đủ từ server: bỏ dòng đã đồng bộ không còn, giữ dòng chờ gửi', () async {
    await db.insertLocalTransaction(toCompanion(_tx('merged-away')));
    await db.insertLocalTransaction(toCompanion(_tx('waiting', synced: false)));

    await repo(RouteAdapter((o) => respondJson({'success': true, 'data': []}))).getTransactions();

    expect((await db.getAllTransactions()).map((r) => r.id), ['waiting']);
  });

  test('một mục luôn bị 500 không chặn mục sau', () async {
    for (final (i, id) in ['bad', 'good'].indexed) {
      await db.enqueueSync(SyncQueueCompanion.insert(
        clientRequestId: id,
        endpoint: '/api/v1/transactions',
        payload: jsonEncode({'clientRequestId': id}),
        createdAt: DateTime.utc(2026, 9, 1 + i),
      ));
    }
    final adapter = RouteAdapter((o) => (o.data as Map)['clientRequestId'] == 'bad'
        ? respondJson({'success': false, 'error': {'code': 'X', 'message': 'x'}}, status: 500)
        : respondJson({'success': true, 'data': null}));

    expect(await SyncService(db: db, apiClient: testApiClient(adapter)).processQueue(), 1);
    expect((await db.getPendingSyncItems()).single.clientRequestId, 'bad');
  });

  test('trả nợ gửi lại sau lỗi giữ nguyên clientRequestId, thành công thì lần sau đổi mã', () async {
    var fail = true;
    final adapter = RouteAdapter((o) {
      if (fail) throwNetworkDown(o);
      return respondJson({
        'success': true,
        'data': {'id': 'l1', 'direction': 'borrow', 'title': 't', 'counterparty': 'c', 'principalCents': 1, 'remainingCents': 1, 'status': 'open'},
      });
    });
    final loans = LoansRepository(apiClient: testApiClient(adapter));
    Future<void> pay() => loans.repay(loanId: 'l1', amountCents: BigInt.one);

    await expectLater(pay(), throwsA(isA<NetworkException>()));
    fail = false;
    await pay().catchError((_) {});
    await pay().catchError((_) {});

    final ids = [for (final r in adapter.requests) (r.data as Map)['clientRequestId']];
    expect(ids[0], ids[1]);
    expect(ids[2], isNot(ids[1]));
  });

  test('tải tệp gặp 401: làm mới token rồi gửi lại được', () async {
    var uploads = 0;
    final adapter = RouteAdapter((o) {
      if (o.path.contains('/auth/refresh')) {
        return respondJson({'success': true, 'data': {'accessToken': 'new', 'refreshToken': 'r2'}});
      }
      uploads++;
      return uploads == 1
          ? respondJson({'success': false, 'error': {'code': 'UNAUTHORIZED', 'message': 'x'}}, status: 401)
          : respondJson({'success': true, 'data': null});
    });
    final storage = InMemoryTokenStorage();
    await storage.saveTokens(accessToken: 'old', refreshToken: 'r1');

    await testApiClient(adapter, storage: storage).uploadFile(
          '/api/v1/upload',
          formData: FormData.fromMap({'file': MultipartFile.fromString('x', filename: 'a.txt')}),
          fromJsonT: (j) => j,
        );

    expect(uploads, 2);
  });
}
