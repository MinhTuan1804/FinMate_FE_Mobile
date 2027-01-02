import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:finmate/core/database/sync_service.dart';
import 'package:finmate/core/network/api_client.dart';
import 'package:finmate/core/database/pending_totals.dart';
import 'package:finmate/core/native/widget_refresh_bridge.dart';
import 'package:finmate/features/transactions/presentation/controllers/data_refresh.dart';
import 'package:finmate/features/transactions/presentation/controllers/transaction_controller.dart';
import 'package:finmate/core/database/tables/transactions_table.dart';
import 'package:finmate/core/database/tables/pending_messages_table.dart';
import 'package:finmate/core/database/tables/sync_queue_table.dart';
import 'package:finmate/core/database/tables/user_category_memory_table.dart';
import 'package:finmate/features/auth/presentation/controllers/auth_controller.dart';

part 'app_database.g.dart';

/// Database của NGƯỜI DÙNG ĐANG ĐĂNG NHẬP (mỗi người một tệp). Đăng xuất không xóa gì: dữ liệu chưa đồng bộ nằm ở đây và phải sống sót.
/// Chưa đăng nhập thì chỉ là một database rỗng trong bộ nhớ.
final Provider<AppDatabase> databaseProvider = Provider<AppDatabase>((ref) {
  final userId = ref.watch(currentUserIdProvider);
  final db = userId == null ? AppDatabase.forTesting(NativeDatabase.memory()) : AppDatabase.forUser(userId);
  // Chỉ người đã đăng nhập mới có bản lưu để mở khi mất mạng (đồng bộ khi có mạng lại: xem [offlineSyncProvider]).
  final api = ref.read(apiClientProvider);
  if (userId != null) {
    api.responseCache = db;
  }
  ref.onDispose(() {
    if (identical(api.responseCache, db)) {
      api.responseCache = null;
    }
    db.close();
  });
  return db;
});

/// Chu kỳ dò mạng và gửi những gì còn chờ; tách ra để test chỉnh được
final offlineSyncIntervalProvider = Provider<Duration>((ref) => const Duration(seconds: 5));

/// Có mạng lại thì gửi hàng đợi của người đang đăng nhập rồi làm mới số liệu như sau mọi lần ghi giao dịch.
/// Provider riêng mà không provider nào phụ thuộc, để được invalidate các màn (chúng đều phụ thuộc [databaseProvider]).
final Provider<void> offlineSyncProvider = Provider<void>((ref) {
  final db = ref.watch(databaseProvider);
  final api = ref.read(apiClientProvider);
  if (ref.watch(currentUserIdProvider) == null) return;
  // Widget nhận đúng phần cộng thêm mà trang chủ đang dùng
  ref.listen(pendingTotalsProvider, (_, next) {
    final totals = next.valueOrNull;
    if (totals != null) setWidgetPending(totals.toWidgetJson()).ignore();
  }, fireImmediately: true);
  Future<void> send() async {
    try {
      final synced = await SyncService(db: db, apiClient: api).processQueue();
      // Kể cả khi không gửi được gì: khoản bị server từ chối đủ số lần phải thôi được cộng tạm
      ref.invalidate(pendingTotalsProvider);
      if (synced == 0) return;
      ref.invalidate(transactionControllerProvider);
      await refreshDerivedData(ref);
    } catch (e) {
      debugPrint('[OfflineSync] $e'); // đồng bộ nền: lỗi để lần có mạng sau thử lại
    }
  }

  // Còn chờ gửi = chưa bị server từ chối đủ số lần (khoản đã "failed" không gửi và không cộng tạm nữa)
  Future<int> waiting() async => (await db.getPendingSyncItems()).where((i) => i.retryCount < SyncService.maxRetries).length;

  var lastWaiting = -1;
  Future<int> refreshPending() async {
    final count = await waiting();
    if (lastWaiting >= 0 && count != lastWaiting) ref.invalidate(pendingTotalsProvider);
    return lastWaiting = count;
  }

  // Câu chat/giọng nói chờ gửi KHÔNG gửi ngầm ở đây: kết quả (bản nháp cần xác nhận) chỉ nằm trong màn trợ lý,
  // gửi khi chưa mở màn đó thì tắt app là mất. Trợ lý tự gửi khi được mở.
  final backoff = RetryBackoff();
  Future<void> sendWaiting() async {
    final before = await refreshPending(); // hàng đợi có thể đổi từ chỗ không gọi refreshDerivedData
    if (before == 0) return backoff.reset();
    if (!backoff.ready()) return;
    await send();
    backoff.result(progressed: await waiting() < before);
  }

  Future<void> onBackOnline() {
    backoff.reset(); // vừa có mạng lại: gửi ngay
    return send();
  }

  // Không đợi lượt hỏi cấu hình 60 giây: đang mất mạng thì dò mỗi vài giây; còn việc chờ gửi (kể cả từ lần mở app trước) thì gửi.
  var busy = false;
  Future<void> tick() async {
    if (busy) return;
    busy = true;
    try {
      if (api.offline.value) {
        await refreshPending();
        await api.get('/api/v1/app-config', cacheOffline: false, fromJsonT: (json) => json); // thành công thì onBackOnline chạy
      } else {
        await sendWaiting();
        // Đã gửi nhưng số của server chưa tải lại (app bị tắt giữa chừng, hoặc lần tải trước lỗi): tải lại để thôi cộng tạm
        if (!api.offline.value && await db.lastSettlingId() != null) await refreshDerivedData(ref);
      }
    } catch (_) {
      // chưa có mạng: chu kỳ sau thử lại
    } finally {
      busy = false;
    }
  }

  final timer = Timer.periodic(ref.watch(offlineSyncIntervalProvider), (_) => tick());
  api.onBackOnline = onBackOnline;
  ref.onDispose(() {
    timer.cancel();
    if (api.onBackOnline == onBackOnline) api.onBackOnline = null;
  });
});

@DriftDatabase(tables: [LocalTransactions, SyncQueue, UserCategoryMemory, PendingMessages])
class AppDatabase extends _$AppDatabase implements ResponseCache {
  /// Tệp riêng của một người dùng. Tệp dùng chung của bản cũ (`finmate_local.sqlite`) được gán cho người đăng nhập đầu tiên sau khi nâng cấp.
  AppDatabase.forUser(String userId, {Directory? directory}) : super(_openUserConnection(userId, directory));

  AppDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 2) await m.createTable(userCategoryMemory);
          if (from < 3) await m.createTable(pendingMessages);
          if (from < 4) await m.addColumn(localTransactions, localTransactions.categoryName);
        },
        // Bảng thô (không qua drift codegen), tạo nếu chưa có ở mọi lần mở: bản đệm phản hồi GET, khoản đã gửi nhưng số của server
        // chưa tải lại (xem [settlingItems]) và lý do server từ chối một khoản
        beforeOpen: (_) async {
          await customStatement('CREATE TABLE IF NOT EXISTS cached_responses (key TEXT NOT NULL PRIMARY KEY, body TEXT NOT NULL)');
          await customStatement('CREATE TABLE IF NOT EXISTS settling_items (id INTEGER PRIMARY KEY AUTOINCREMENT, payload TEXT NOT NULL, created_at INTEGER NOT NULL)');
          await customStatement('CREATE TABLE IF NOT EXISTS sync_errors (client_request_id TEXT NOT NULL PRIMARY KEY, message TEXT NOT NULL)');
        },
      );

  /// Khoản đã lên server nhưng số dư/tổng của server đang hiện chưa gồm nó: vẫn phải cộng tạm, nếu không số hiện ra bị lệch
  /// (đặc biệt khi app bị tắt giữa lúc đồng bộ rồi mở lại khi mất mạng). Xóa sau khi tải lại số mới.
  Future<List<SyncQueueData>> settlingItems() async {
    final rows = await customSelect('SELECT id, payload, created_at FROM settling_items ORDER BY id').get();
    return [
      for (final r in rows)
        SyncQueueData(
          id: r.read<int>('id'),
          clientRequestId: '',
          endpoint: '',
          payload: r.read<String>('payload'),
          createdAt: DateTime.fromMillisecondsSinceEpoch(r.read<int>('created_at')),
          retryCount: 0,
        ),
    ];
  }

  Future<void> addSettling(SyncQueueData item) =>
      customStatement('INSERT INTO settling_items (payload, created_at) VALUES (?, ?)', [item.payload, item.createdAt.millisecondsSinceEpoch]);

  Future<int?> lastSettlingId() async => (await customSelect('SELECT MAX(id) AS id FROM settling_items').getSingle()).read<int?>('id');

  Future<void> clearSettling(int upTo) => customStatement('DELETE FROM settling_items WHERE id <= ?', [upTo]);

  Future<void> saveSyncError(String clientRequestId, String message) =>
      customStatement('INSERT OR REPLACE INTO sync_errors (client_request_id, message) VALUES (?, ?)', [clientRequestId, message]);

  /// Khoản server đã từ chối đủ số lần (còn nằm trong hàng đợi, không được gửi nữa) kèm lý do
  Future<List<({SyncQueueData item, String? error})>> failedItems() async {
    final errors = {
      for (final r in await customSelect('SELECT client_request_id, message FROM sync_errors').get())
        r.read<String>('client_request_id'): r.read<String>('message'),
    };
    return [
      for (final i in await getPendingSyncItems())
        if (i.retryCount >= SyncService.maxRetries) (item: i, error: errors[i.clientRequestId]),
    ];
  }

  Future<void> retryFailed(String clientRequestId) => transaction(() async {
        await (update(syncQueue)..where((t) => t.clientRequestId.equals(clientRequestId))).write(const SyncQueueCompanion(retryCount: Value(0)));
        await (update(localTransactions)..where((t) => t.clientRequestId.equals(clientRequestId)))
            .write(const LocalTransactionsCompanion(syncStatus: Value('pending')));
        await customStatement('DELETE FROM sync_errors WHERE client_request_id = ?', [clientRequestId]);
      });

  Future<void> discardQueued(String clientRequestId) => transaction(() async {
        await removeSyncItemByClientRequestId(clientRequestId);
        await deleteTransactionByClientRequestId(clientRequestId);
        await customStatement('DELETE FROM sync_errors WHERE client_request_id = ?', [clientRequestId]);
      });

  /// Xóa tệp database của một người dùng (khi người dùng xóa tài khoản)
  static Future<void> deleteUserFiles(String userId, {Directory? directory}) async {
    final dir = directory ?? await getApplicationDocumentsDirectory();
    for (final suffix in const ['', '-wal', '-shm', '-journal']) {
      final file = File('${p.join(dir.path, _fileName(userId))}$suffix');
      if (await file.exists()) await file.delete();
    }
  }

  @override
  Future<String?> cachedResponse(String key) async {
    final row = await customSelect('SELECT body FROM cached_responses WHERE key = ?', variables: [Variable.withString(key)]).getSingleOrNull();
    return row?.read<String>('body');
  }

  @override
  Future<List<String>> cachedKeys(String prefix, {required int limit}) async {
    final rows = await customSelect(
      'SELECT key FROM cached_responses WHERE key LIKE ? ORDER BY rowid DESC LIMIT ?',
      variables: [Variable.withString('$prefix%'), Variable.withInt(limit)],
    ).get();
    return [for (final r in rows) r.read<String>('key')];
  }

  @override
  Future<void> saveResponse(String key, String body) =>
      customStatement('INSERT OR REPLACE INTO cached_responses (key, body) VALUES (?, ?)', [key, body]);

  // Hàng chờ câu chat/giọng nói chưa phân tích được vì mất mạng
  Future<void> insertPending(PendingMessagesCompanion entry) => into(pendingMessages).insert(entry, mode: InsertMode.insertOrIgnore);

  Future<List<PendingMessage>> allPending() => (select(pendingMessages)..orderBy([(t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.asc)])).get();

  Future<int> deletePending(String id) => (delete(pendingMessages)..where((t) => t.id.equals(id))).go();

  // Bộ nhớ danh mục riêng
  Future<UserCategoryMemoryData?> categoryMemory(String merchantKey, String itemKey) =>
      (select(userCategoryMemory)..where((t) => t.merchantKey.equals(merchantKey) & t.itemKey.equals(itemKey))).getSingleOrNull();

  /// Người dùng xác nhận [itemKey] thuộc [categorySlug]: cùng danh mục thì tăng số lần, khác thì lựa chọn mới nhất thắng và đếm lại từ 1
  Future<void> rememberCategory({String merchantKey = '', required String itemKey, required String categorySlug, DateTime? now}) async {
    final existing = await categoryMemory(merchantKey, itemKey);
    final count = existing != null && existing.categorySlug == categorySlug ? existing.confirmCount + 1 : 1;
    await into(userCategoryMemory).insert(
      UserCategoryMemoryCompanion.insert(
        merchantKey: Value(merchantKey),
        itemKey: itemKey,
        categorySlug: categorySlug,
        confirmCount: Value(count),
        updatedAt: now ?? DateTime.now(),
      ),
      mode: InsertMode.insertOrReplace,
    );
  }

  // Transactions Queries
  Future<List<LocalTransaction>> getAllTransactions() => select(localTransactions).get();

  Future<List<LocalTransaction>> getTransactionsByStatus(String status) =>
      (select(localTransactions)..where((tbl) => tbl.status.equals(status))).get();

  Future<int> insertLocalTransaction(LocalTransactionsCompanion entry) =>
      into(localTransactions).insert(entry, mode: InsertMode.insertOrReplace);

  /// Bỏ các dòng đã đồng bộ, đã xác nhận khớp bộ lọc; [after] chỉ bỏ dòng mới hơn mốc đó
  Future<int> deleteSyncedTransactions({String? type, String? categoryId, DateTime? from, DateTime? to, DateTime? after}) =>
      (delete(localTransactions)
            ..where((t) => Expression.and([
                  t.syncStatus.equals('synced'),
                  t.status.equals('Confirmed'),
                  if (type != null) t.transactionType.equals(type),
                  if (categoryId != null) t.categoryId.equals(categoryId),
                  if (from != null) t.transactedAt.isBiggerOrEqualValue(from),
                  if (to != null) t.transactedAt.isSmallerOrEqualValue(to),
                  if (after != null) t.transactedAt.isBiggerThanValue(after),
                ])))
          .go();

  Future<int> deleteTransactionByClientRequestId(String clientRequestId) =>
      (delete(localTransactions)..where((t) => t.clientRequestId.equals(clientRequestId))).go();

  Future<int> deleteTransactionById(String id) =>
      (delete(localTransactions)..where((t) => t.id.equals(id))).go();

  /// Đánh dấu giao dịch không thể đồng bộ (server từ chối quá số lần cho phép)
  Future<int> markSyncFailed(String clientRequestId) =>
      (update(localTransactions)..where((t) => t.clientRequestId.equals(clientRequestId)))
          .write(const LocalTransactionsCompanion(syncStatus: Value('failed')));

  Future<bool> updateTransactionStatus(String id, String status, String syncStatus) async {
    final count = await (update(localTransactions)..where((t) => t.id.equals(id))).write(
      LocalTransactionsCompanion(
        status: Value(status),
        syncStatus: Value(syncStatus),
      ),
    );
    return count > 0;
  }

  // SyncQueue Queries (FIFO)
  Future<int> enqueueSync(SyncQueueCompanion entry) =>
      into(syncQueue).insert(entry, mode: InsertMode.insertOrReplace);

  Future<List<SyncQueueData>> getPendingSyncItems() =>
      (select(syncQueue)..orderBy([(t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.asc)])).get();

  Future<int> pendingSyncCount() async => (await select(syncQueue).get()).length;


  /// Giao dịch ở máy mà server đã từ chối nhiều lần (xem [markSyncFailed]); chúng được giữ lại chứ không xóa
  Future<int> failedSyncCount() async => (await (select(localTransactions)..where((t) => t.syncStatus.equals('failed'))).get()).length;

  /// Xóa toàn bộ dữ liệu cục bộ (khi đăng xuất/hết phiên) để không lộ dữ liệu cho người dùng sau
  Future<void> clearAll() async {
    await delete(localTransactions).go();
    await delete(syncQueue).go();
    await delete(userCategoryMemory).go();
    await delete(pendingMessages).go();
    await customStatement('DELETE FROM cached_responses');
    await customStatement('DELETE FROM settling_items');
    await customStatement('DELETE FROM sync_errors');
  }

  /// Bỏ một giao dịch còn chờ gửi khỏi hàng đợi (người dùng huỷ trước khi nó lên server)
  Future<int> removeSyncItemByClientRequestId(String clientRequestId) =>
      (delete(syncQueue)..where((t) => t.clientRequestId.equals(clientRequestId))).go();

  Future<int> removeSyncItem(int id) =>
      (delete(syncQueue)..where((t) => t.id.equals(id))).go();

  Future<int> incrementRetryCount(int id, int currentCount) =>
      (update(syncQueue)..where((t) => t.id.equals(id))).write(
        SyncQueueCompanion(retryCount: Value(currentCount + 1)),
      );
}

/// Tệp dùng chung của bản cũ không thuộc về ai nên KHÔNG giao cho người đăng nhập đầu tiên: giao nhầm thì giao dịch chưa gửi của người này
/// bị gửi bằng ví của người kia và bị server từ chối. Nếu còn giao dịch chưa gửi thì giữ nguyên ở một tệp riêng (không code nào đọc),
/// ngược lại nó chỉ là bộ đệm đọc từ server nên xóa.
Future<void> _retireLegacyFile(Directory dir) async {
  final legacy = File(p.join(dir.path, 'finmate_local.sqlite'));
  if (!await legacy.exists()) return;
  var hasUnsynced = false;
  try {
    final old = AppDatabase.forTesting(NativeDatabase(legacy));
    hasUnsynced = await old.pendingSyncCount() > 0;
    await old.close();
  } catch (_) {
    hasUnsynced = true; // không đọc được thì giữ lại, đừng xóa
  }
  final quarantine = File(p.join(dir.path, 'finmate_local_legacy_unsynced.sqlite'));
  if (hasUnsynced && !await quarantine.exists()) {
    await legacy.rename(quarantine.path);
  } else if (!hasUnsynced) {
    await legacy.delete();
  }
  for (final suffix in const ['-wal', '-shm', '-journal']) {
    final extra = File('${legacy.path}$suffix');
    if (await extra.exists()) await extra.delete();
  }
}

String _fileName(String userId) => 'finmate_local_$userId.sqlite';

LazyDatabase _openUserConnection(String userId, Directory? directory) {
  return LazyDatabase(() async {
    final dir = directory ?? await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, _fileName(userId)));
    await _retireLegacyFile(dir);
    return NativeDatabase.createInBackground(file);
  });
}
