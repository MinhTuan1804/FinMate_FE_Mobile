import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finmate/core/network/api_exceptions.dart';
import 'package:finmate/features/assistant/data/assistant_repository.dart';
import 'package:finmate/features/assistant/domain/agent_answer.dart';
import 'package:finmate/features/assistant/domain/assistant_models.dart';
import 'package:finmate/features/assistant/presentation/controllers/assistant_controller.dart';
import 'package:finmate/features/assistant/presentation/widgets/chat_cards.dart';
import '../../fixtures/fixture.dart';

/// Hỏi AI Financial Agent (`POST /agent/ask`): thẻ trả lời có kết luận, "Vì sao?" và thẻ đề xuất. Agent chỉ đề xuất, người dùng bấm mới đặt hạn mức.
/// JSON có hình dạng đúng như `AgentAnswerDto` trong docs/agent-api.md.
const _answeredJson = {
  'status': 'answered',
  'message': null,
  'claims': [
    {'text': 'Bạn đang có 100.000.000 đồng.', 'evidenceIds': ['balance']},
  ],
  'evidence': [
    {
      'id': 'balance',
      'key': 'total_balance',
      'valueVnd': 100000000,
      'text': 'Tổng số dư các tài khoản',
      'unit': 'VND',
      'source': 'confirmed',
      'asOf': '2026-11-07T10:00:00+07:00',
      'confidence': 1.0,
      'sourceName': null,
      'sourceUrl': null,
    },
    {'id': 'doc', 'key': 'note', 'valueVnd': null, 'text': 'Đoạn tài liệu', 'unit': '', 'source': 'document', 'asOf': null, 'confidence': 0.857, 'sourceName': 'Cục Thống kê'},
  ],
  'verdict': 'tight',
  'traceId': '3f2504e0-4f89-11d3-9a0c-0305e82c3301',
  'usedTemplate': false,
  'suggestedActions': [
    {'kind': 'set_budget_limit', 'title': 'Đặt hạn mức Ăn uống', 'amountVnd': 3000000, 'date': null, 'categorySlug': 'food', 'categoryName': 'Ăn uống', 'evidenceIds': ['balance']},
    {'kind': 'wait_until', 'title': 'Nên đợi', 'amountVnd': null, 'date': '2026-12-04', 'categorySlug': null, 'categoryName': null, 'evidenceIds': []},
  ],
};

class _Repo extends AssistantRepository {
  final Map<String, dynamic> answer;
  final Object? failWith;

  /// Phản hồi của chat (`POST /transactions/chat`) cho mọi câu: mặc định server gắn `ask_agent` (câu kế hoạch)
  final ChatReply chatReply;
  final List<String> asked = [];
  final List<String> chatted = [];
  final List<DateTime> reminders = [];
  final List<BigInt> checked = [];
  Object? reminderFails;

  @override
  Future<bool> schedulePurchaseReminder(DateTime date) async {
    if (reminderFails != null) throw reminderFails!;
    reminders.add(date);
    return true;
  }

  @override
  Future<PurchaseAssessment> purchaseCheck(PurchaseDraft draft) async {
    checked.add(draft.amountCents);
    return const PurchaseAssessment(verdict: 'fits_plan', summary: 'Hợp kế hoạch.');
  }

  _Repo(this.answer, {this.failWith, this.chatReply = const ChatReply(action: ChatAction.reply, intent: 'ask_agent')})
      : super(apiClient: testApiClient(RouteAdapter((o) => respondJson({'success': true}))));

  @override
  Future<ChatReply> chat(String text, {String? accountId, String? clientRequestId, Map<String, dynamic>? itemContext, DateTime? saidAt}) async {
    chatted.add(text);
    return chatReply;
  }

  @override
  Future<VoiceReply> voiceChat(String filePath, {String? accountId, String? clientRequestId, DateTime? saidAt}) async =>
      VoiceReply(transcript: 'Nếu thu nhập giảm thì sao', chat: chatReply);

  @override
  Future<AgentAnswer> askAgent(String question) async {
    asked.add(question);
    if (failWith != null) throw failWith!;
    return AgentAnswer.fromJson(answer);
  }
}

/// Agent chỉ trả lời khi test cho phép, để quan sát trạng thái "đang chờ agent".
class _SlowRepo extends _Repo {
  final Completer<AgentAnswer> gate;

  _SlowRepo(this.gate) : super(_answeredJson);

  @override
  Future<AgentAnswer> askAgent(String question) => gate.future;
}

void main() {
  late List<(String, BigInt)> limits;
  late List<(String, BigInt, DateTime?)> createdGoals;
  late List<(String, DateTime)> changedDeadlines;
  late List<String> openedLoans;
  late List<String> undoLog;
  Object? limitFails;
  Object? changeFails;
  var undoFails = false;

  AssistantController controller(_Repo repo, {bool withLimit = true}) => AssistantController(
        repository: repo,
        retryEvery: null,
        openLoan: openedLoans.add,
        deleteGoal: (id) async => undoLog.add('deleteGoal:$id'),
        createGoal: (name, target, deadline) async {
          createdGoals.add((name, target, deadline));
          return 'goal-${createdGoals.length}';
        },
        changeGoalDeadline: (id, deadline) async {
          if (changeFails != null) throw changeFails!;
          changedDeadlines.add((id, deadline));
          return () async => undoLog.add('deadline:$id');
        },
        setBudgetLimit: withLimit
            ? (slug, cents) async {
                if (limitFails != null) throw limitFails!;
                limits.add((slug, cents));
                return () async {
                  if (undoFails) throw StateError('không hoàn tác được');
                  undoLog.add('limit:$slug');
                };
              }
            : null,
      );

  setUp(() {
    limits = [];
    createdGoals = [];
    changedDeadlines = [];
    openedLoans = [];
    undoLog = [];
    limitFails = null;
    changeFails = null;
    undoFails = false;
  });

  group('đọc phản hồi', () {
    test('AgentAnswerDto thành câu trả lời: kết luận, mệnh đề, bằng chứng, thẻ đề xuất', () {
      final a = AgentAnswer.fromJson(_answeredJson);

      expect(a.isAnswered, isTrue);
      expect(a.verdict, 'tight');
      expect(a.claims.single.evidenceIds, ['balance']);
      expect(a.evidence, hasLength(2));
      expect(a.evidence.first.valueVnd, BigInt.from(100000000));
      expect(a.evidence.last.valueVnd, isNull, reason: 'bằng chứng chỉ là chữ không có số tiền');
      expect(a.evidenceById('balance')!.source, 'confirmed');
      expect(a.suggestedActions.first.canApply, isTrue);
      expect(a.suggestedActions.last.canApply, isTrue, reason: 'wait_until có ngày: nút "Nhắc tôi" hẹn đúng ngày đó');
      expect(const AgentSuggestedAction(kind: AgentSuggestedAction.waitUntil, title: 'Nên đợi').canApply, isFalse, reason: 'không có ngày thì không có gì để nhắc');
      expect(a.suggestedActions.last.date, DateTime(2026, 12, 4));
    });

    test('thiếu trường vẫn đọc được: không ném, trạng thái mặc định là thiếu dữ liệu', () {
      final a = AgentAnswer.fromJson(const {});

      expect(a.status, AgentAnswer.insufficientData);
      expect(a.claims, isEmpty);
      expect(a.suggestedActions, isEmpty);
    });
  });

  // Một ô nhập cho cả chat lẫn agent: chat luôn được hỏi trước; server gắn `ask_agent` cho câu kế hoạch và `out_of_scope` cho câu chat không hiểu.
  group('tự chuyển sang agent (không có công tắc)', () {
    test('câu kế hoạch (ask_agent): chỉ hỏi agent một lần, hiện MỘT thẻ, chat không ghi và không có lời đáp thừa', () async {
      final repo = _Repo(_answeredJson);
      final c = controller(repo);

      await c.send('Mua xe 600 triệu sau 2 năm được không?');

      expect(repo.chatted, ['Mua xe 600 triệu sau 2 năm được không?']);
      expect(repo.asked, ['Mua xe 600 triệu sau 2 năm được không?']);
      final m = c.state.messages;
      expect(m, hasLength(2));
      expect((m[0] as UserText).text, 'Mua xe 600 triệu sau 2 năm được không?');
      expect((m[1] as AgentCard).answer.verdict, 'tight');
      expect(c.state.isSending, isFalse);
    });

    test('trong lúc chờ agent: isAskingAgent bật (màn hình hiện dòng "có thể mất vài chục giây"), xong hoặc lỗi thì tắt', () async {
      final gate = Completer<AgentAnswer>();
      final c = controller(_SlowRepo(gate));

      final sending = c.send('Nếu mất việc tôi sống được bao lâu?');
      await Future<void>.delayed(Duration.zero);
      expect(c.state.isAskingAgent, isTrue);
      expect(c.state.isSending, isTrue);

      gate.complete(AgentAnswer.fromJson(_answeredJson));
      await sending;
      expect(c.state.isAskingAgent, isFalse);
      expect(c.state.isSending, isFalse);

      final failing = controller(_Repo(_answeredJson, failWith: StateError('lỗi')));
      await failing.send('Nếu mất việc tôi sống được bao lâu?');
      expect(failing.state.isAskingAgent, isFalse);
    });

    test('câu chat không hiểu (out_of_scope): agent trả lời thay, câu "chỉ giúp ghi chi tiêu" của chat không hiện', () async {
      final repo = _Repo(
        {'status': 'refused', 'message': 'Mình chỉ hỗ trợ tài chính cá nhân.', 'claims': [], 'evidence': [], 'suggestedActions': []},
        chatReply: const ChatReply(action: ChatAction.reply, intent: 'out_of_scope', replyText: 'Mình chỉ giúp ghi chi tiêu.'),
      );
      final c = controller(repo);

      await c.send('Lạm phát năm nay bao nhiêu?');

      expect(repo.asked, ['Lạm phát năm nay bao nhiêu?']);
      expect(c.state.messages.whereType<AssistantText>(), isEmpty);
      expect(c.state.messages.whereType<AgentCard>().single.answer.status, AgentAnswer.refused);
    });

    test('câu chat không hiểu mà agent lỗi: giữ lời đáp cũ của chat, không hiện lỗi', () async {
      final c = controller(_Repo(
        _answeredJson,
        failWith: NetworkException(),
        chatReply: const ChatReply(action: ChatAction.reply, intent: 'out_of_scope', replyText: 'Mình chỉ giúp ghi chi tiêu.'),
      ));

      await c.send('Thời tiết hôm nay thế nào');

      expect(c.state.messages.whereType<AgentCard>(), isEmpty);
      expect((c.state.messages.last as AssistantText).text, 'Mình chỉ giúp ghi chi tiêu.');
      expect(c.state.isSending, isFalse);
    });

    test('câu kế hoạch mà agent lỗi (429, 503...): hiện lỗi thành một dòng của trợ lý, không có thẻ', () async {
      final c = controller(_Repo(_answeredJson, failWith: NetworkException()));

      await c.send('Nếu thu nhập giảm 30% thì sao?');

      expect(c.state.messages.whereType<AgentCard>(), isEmpty);
      expect((c.state.messages.last as AssistantText).text, isNotEmpty);
      expect(c.state.isSending, isFalse);
    });

    test('câu thường (chào hỏi, ghi chép, đã có thẻ riêng) không đụng tới agent', () async {
      for (final intent in ['greet', 'ask_spending', 'evaluate_purchase', 'needs_amount']) {
        final repo = _Repo(_answeredJson, chatReply: ChatReply(action: ChatAction.reply, intent: intent, replyText: 'Lời của chat'));
        final c = controller(repo);

        await c.send('một câu bất kỳ');

        expect(repo.asked, isEmpty, reason: intent);
        expect((c.state.messages.last as AssistantText).text, 'Lời của chat', reason: intent);
      }
    });

    test('giọng nói: câu kế hoạch cũng chuyển sang agent, với chữ đã nhận dạng', () async {
      final repo = _Repo(_answeredJson);
      final c = controller(repo);

      await c.sendVoice('/tmp/x.m4a');

      expect(repo.asked, ['Nếu thu nhập giảm thì sao']);
      expect((c.state.messages.first as UserText).text, 'Nếu thu nhập giảm thì sao');
      expect(c.state.messages.whereType<AgentCard>(), hasLength(1));
    });
  });

  group('thẻ đề xuất', () {
    Future<(AssistantController, int)> asked() async {
      final c = controller(_Repo(_answeredJson));
      await c.send('Chia ngân sách giúp mình');
      return (c, c.state.messages.whereType<AgentCard>().single.id);
    }

    AgentCard card(AssistantController c) => c.state.messages.whereType<AgentCard>().single;

    test('bấm đặt hạn mức: gọi đúng nhóm và số tiền một lần, thẻ thành đã áp dụng', () async {
      final (c, id) = await asked();

      await c.applyAgentAction(id, 0);
      await c.applyAgentAction(id, 0); // bấm lại không làm gì thêm

      expect(limits, [('food', BigInt.from(3000000))]);
      expect(card(c).applied, {0});
      expect(card(c).applying, isNull);
      expect(card(c).error, isNull);
    });

    test('lỗi khi đặt hạn mức: giữ thẻ để bấm lại, kèm lý do', () async {
      final (c, id) = await asked();
      limitFails = StateError('Bạn chưa có nhóm này.');

      await c.applyAgentAction(id, 0);

      expect(card(c).applied, isEmpty);
      expect(card(c).error, 'Bạn chưa có nhóm này.');

      limitFails = null;
      await c.applyAgentAction(id, 0);
      expect(card(c).applied, {0});
      expect(card(c).error, isNull);
    });

    test('chỉ số ngoài phạm vi, hoặc loại thẻ app chưa biết (backend mới hơn), không gọi gì', () async {
      final repo = _Repo({
        ..._answeredJson,
        'suggestedActions': [
          {'kind': 'something_new', 'title': 'Loại mới', 'amountVnd': 1000, 'date': '2026-12-04', 'categorySlug': 'food'},
        ],
      });
      final c = controller(repo);
      await c.send('Chia ngân sách giúp mình');
      final id = card(c).id;

      await c.applyAgentAction(id, 0);
      await c.applyAgentAction(id, 7);

      expect(limits, isEmpty);
      expect(repo.reminders, isEmpty);
      expect(card(c).applied, isEmpty);
    });

    test('không có hàm đặt hạn mức thì thẻ không áp dụng được và không ném', () async {
      final c = controller(_Repo(_answeredJson), withLimit: false);
      await c.send('Chia ngân sách');

      await c.applyAgentAction(card(c).id, 0);

      expect(card(c).applied, isEmpty);
    });
  });

  group('đề xuất mở rộng: tạo mục tiêu, kiểm tra lại giá thấp hơn, nhắc ngày mua', () {
    final planJson = {
      ..._answeredJson,
      'suggestedActions': [
        {'kind': 'create_goal', 'title': 'Tạo mục tiêu tiết kiệm 600.000.000 đồng trong 24 tháng', 'amountVnd': 600000000, 'date': '2028-11-10'},
        {'kind': 'lower_amount_to', 'title': 'Giảm số tiền mua xuống tối đa 20.000.000 đồng', 'amountVnd': 20000000},
        {'kind': 'wait_until', 'title': 'Hoãn mua tới 04/12/2026', 'date': '2026-12-04'},
        {'kind': 'create_goal', 'title': 'Thiếu số tiền', 'date': '2028-11-10'}, // không đủ dữ liệu: không có nút
      ],
    };

    Future<(AssistantController, _Repo, int)> asked() async {
      final repo = _Repo(planJson);
      final c = controller(repo);
      await c.send('Mua xe 600 triệu sau 2 năm được không?');
      return (c, repo, c.state.messages.whereType<AgentCard>().single.id);
    }

    AgentCard card(AssistantController c) => c.state.messages.whereType<AgentCard>().single;

    test('tạo mục tiêu: người dùng đã bấm nút nên tạo luôn một lần với số tiền và hạn của agent (23:59:59), thẻ "Đã tạo" có id để hoàn tác', () async {
      final (c, _, id) = await asked();

      await c.applyAgentAction(id, 0);
      await c.applyAgentAction(id, 0); // bấm lại không tạo thêm

      expect(createdGoals, [('Mục tiêu tiết kiệm', BigInt.from(600000000), DateTime(2028, 11, 10, 23, 59, 59))]);
      final goal = c.state.messages.whereType<GoalDraftCard>().single;
      expect((goal.status, goal.goalId), (GoalCardStatus.created, 'goal-1'));
      expect(card(c).applied, {0});
    });

    test('đổi hạn mục tiêu (change_goal_deadline): gọi đúng id và hạn mới (23:59:59) một lần; lỗi thì giữ thẻ để bấm lại kèm lý do', () async {
      final repo = _Repo({
        ..._answeredJson,
        'suggestedActions': [
          {'kind': 'change_goal_deadline', 'title': 'Đổi hạn mục tiêu "Mua nhà" thành 5 năm', 'amountVnd': 8333334, 'date': '2031-11-10', 'targetId': 'goal-77'},
          {'kind': 'change_goal_deadline', 'title': 'Thiếu id', 'amountVnd': 1, 'date': '2031-11-10'},
        ],
      });
      final c = controller(repo);
      await c.send('Mục tiêu nhà có khả thi không');
      final id = card(c).id;
      changeFails = StateError('Không tìm thấy mục tiêu này.');

      await c.applyAgentAction(id, 0);
      expect(card(c).applied, isEmpty);
      expect(card(c).error, 'Không tìm thấy mục tiêu này.');

      changeFails = null;
      await c.applyAgentAction(id, 0);
      await c.applyAgentAction(id, 0);
      await c.applyAgentAction(id, 1); // không có id: không có nút, không làm gì

      expect(changedDeadlines, [('goal-77', DateTime(2031, 11, 10, 23, 59, 59))]);
      expect(card(c).applied, {0});
      expect(card(c).answer.suggestedActions[1].canApply, isFalse);
      expect(card(c).answer.suggestedActions[0].applyLabel, 'Đổi hạn');
    });

    test('kiểm tra lại với giá thấp hơn: thêm thẻ mua với giá đó và gọi đánh giá, chỉ đọc', () async {
      final (c, repo, id) = await asked();

      await c.applyAgentAction(id, 1);
      await Future<void>.delayed(Duration.zero);

      final purchase = c.state.messages.whereType<PurchaseCard>().single;
      expect(purchase.purchase.amountCents, BigInt.from(20000000));
      expect(repo.checked, [BigInt.from(20000000)]);
      expect(c.state.messages.whereType<PurchaseCard>().single.status, PurchaseCardStatus.assessed);
      expect(card(c).applied, {1});
    });

    test('nhắc tôi (wait_until): hẹn đúng ngày một lần; lỗi (ngày không hợp lệ) giữ thẻ để bấm lại, kèm lý do', () async {
      final (c, repo, id) = await asked();
      repo.reminderFails = StateError('Ngày nhắc phải sau hôm nay.');

      await c.applyAgentAction(id, 2);
      expect(card(c).applied, isEmpty);
      expect(card(c).error, 'Ngày nhắc phải sau hôm nay.');

      repo.reminderFails = null;
      await c.applyAgentAction(id, 2);
      await c.applyAgentAction(id, 2);

      expect(repo.reminders, [DateTime(2026, 12, 4)]);
      expect(card(c).applied, {2});
      expect(card(c).error, isNull);
    });

    test('thẻ thiếu dữ liệu cho việc của nó (create_goal không có số tiền) không có nút và không làm gì', () async {
      final (c, _, id) = await asked();

      await c.applyAgentAction(id, 3);

      expect(card(c).answer.suggestedActions[3].canApply, isFalse);
      expect(c.state.messages.whereType<GoalDraftCard>(), isEmpty);
    });

    testWidgets('trên màn hình: mỗi loại có nhãn nút riêng và nhãn "xong" riêng', (tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final (c, _, _) = await asked();
      await tester.pumpWidget(ProviderScope(
        overrides: [assistantControllerProvider.overrideWith((ref) => c)],
        child: Consumer(builder: (context, ref, _) {
          final card = ref.watch(assistantControllerProvider).messages.whereType<AgentCard>().single;
          return MaterialApp(home: Scaffold(body: SingleChildScrollView(child: AgentCardView(card: card))));
        }),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Tạo mục tiêu'), findsOneWidget);
      expect(find.text('Kiểm tra lại'), findsOneWidget);
      expect(find.text('Nhắc tôi'), findsOneWidget);
      expect(find.byKey(const ValueKey('agent-action-3')), findsNothing, reason: 'thiếu số tiền: chỉ hiện chữ');

      await tester.tap(find.byKey(const ValueKey('agent-action-2')));
      await tester.pumpAndSettle();

      expect(find.text('Đã hẹn'), findsOneWidget);
      expect(find.text('Nhắc tôi'), findsNothing);
    });
  });

  group('thẻ trên màn hình', () {
    Future<AssistantController> pump(WidgetTester tester, Map<String, dynamic> answer) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final c = controller(_Repo(answer));
      await c.send('Hỏi gì đó');
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(), // vòng lặp bơm nhiều lần: không dùng key thì ProviderScope cũ giữ lại bộ điều khiển đầu tiên
        overrides: [assistantControllerProvider.overrideWith((ref) => c)],
        child: Consumer(builder: (context, ref, _) {
          final card = ref.watch(assistantControllerProvider).messages.whereType<AgentCard>().single;
          return MaterialApp(home: Scaffold(body: SingleChildScrollView(child: AgentCardView(card: card))));
        }),
      ));
      await tester.pumpAndSettle();
      return c;
    }

    testWidgets('hiện kết luận, mệnh đề và dòng cảnh báo; "Vì sao?" mở ra nguồn, ngày và độ tin cậy (không phần trăm)', (tester) async {
      await pump(tester, _answeredJson);

      expect(find.byKey(const ValueKey('agent-verdict')), findsOneWidget);
      expect(find.text('Cần cân nhắc'), findsOneWidget);
      expect(find.text('Bạn đang có 100.000.000 đồng.'), findsOneWidget);
      expect(find.textContaining('không đưa lời khuyên đầu tư'), findsOneWidget);
      expect(find.text('Tổng số dư các tài khoản'), findsNothing, reason: 'bằng chứng chỉ hiện khi mở "Vì sao?"');

      await tester.tap(find.byKey(const ValueKey('agent-why')));
      await tester.pumpAndSettle();

      expect(find.text('Tổng số dư các tài khoản'), findsOneWidget);
      expect(find.text('100.000.000 ₫'), findsOneWidget);
      expect(find.textContaining('đã xác nhận · 07/11/2026 · độ tin cậy 1,00'), findsOneWidget);
      expect(find.textContaining('theo tài liệu · Cục Thống kê · độ tin cậy 0,86'), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
    });

    testWidgets('câu kiến thức: khung đề "Nguồn tham khảo", đoạn tài liệu không gắn độ tin cậy', (tester) async {
      await pump(tester, {
        'status': 'answered',
        'claims': [
          {'text': 'Theo tài liệu, nên đợi 4 ngày.', 'evidenceIds': ['kb:1']},
        ],
        'evidence': [
          {'id': 'kb:1', 'key': 'knowledge', 'valueVnd': null, 'text': 'Quy tắc đợi 4 ngày', 'unit': 'text', 'source': 'document', 'asOf': '2026-12-01T10:00:00+07:00', 'confidence': 1.0, 'sourceName': 'FinMate'},
        ],
        'suggestedActions': [],
      });

      expect(find.text('Nguồn tham khảo'), findsOneWidget);
      expect(find.text('Chi tiết số liệu'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('agent-why')));
      await tester.pumpAndSettle();

      expect(find.textContaining('theo tài liệu · FinMate · 01/12/2026'), findsOneWidget);
      expect(find.textContaining('độ tin cậy'), findsNothing);
    });

    testWidgets('dự báo mục tiêu chưa khả thi: kết luận trước, lý do ngắn, số chính nổi bật, gợi ý kéo dài thời hạn; chi tiết số liệu không lộ mã kỹ thuật', (tester) async {
      Map<String, dynamic> ev(String id, int? value, String text, {String source = 'estimated'}) =>
          {'id': id, 'key': id, 'valueVnd': value, 'text': text, 'unit': value == null ? 'label' : 'VND', 'source': source, 'asOf': '2026-11-26T10:00:00+07:00', 'confidence': 0.7};
      final forecast = {
        'status': 'answered',
        'message': null,
        'claims': [
          {'text': 'Mục tiêu 600.000.000 đồng trong 24 tháng khó đạt với mức tiết kiệm hiện tại.', 'evidenceIds': ['price']},
          {'text': 'Theo kịch bản cơ sở, sau 24 tháng bạn còn thiếu 264.000.000 đồng.', 'evidenceIds': ['shortfall_base']},
          {'text': 'Nếu kéo dài lên 5 năm thì mỗi tháng cần góp 8.333.334 đồng.', 'evidenceIds': ['alt_1_monthly']},
        ],
        'evidence': [
          ev('price', 600000000, 'Giá mục tiêu do người dùng nêu'),
          ev('shortfall_base', 264000000, 'Kịch bản base: còn thiếu sau 24 tháng'),
          ev('scenario_base', 10000000, 'Kịch bản base: dư mỗi tháng'),
          ev('alt_1_monthly', 8333334, 'Nếu kéo dài lên 60 tháng (5 năm) thì cần góp mỗi tháng'),
          ev('assumption:general_price_growth:v1', null, 'Giá cả nói chung tăng khoảng 3,31% mỗi năm', source: 'document'),
          ev('verdict', null, 'verdict: infeasible (horizon 24 tháng, nhóm thu nhập stable)'),
        ],
        'verdict': 'infeasible',
        'suggestedActions': [
          {'kind': 'create_goal', 'title': 'Tạo mục tiêu tiết kiệm 600.000.000 đồng trong 24 tháng', 'amountVnd': 600000000, 'date': '2028-11-26', 'evidenceIds': ['price']},
          {'kind': 'create_goal', 'title': 'Tạo mục tiêu 5 năm · góp 8.333.334 đồng/tháng', 'amountVnd': 600000000, 'date': '2031-11-26', 'evidenceIds': ['alt_1_monthly']},
        ],
      };
      await pump(tester, forecast);

      expect(find.text('Khó đạt'), findsOneWidget);
      expect(find.text('Mục tiêu 600.000.000 đồng trong 24 tháng khó đạt với mức tiết kiệm hiện tại.'), findsOneWidget, reason: 'kết luận đứng đầu');
      expect(find.text('Vì sao'), findsOneWidget);
      expect(find.text('Theo kịch bản cơ sở, sau 24 tháng bạn còn thiếu 264.000.000 đồng.'), findsOneWidget);
      // hai số chính nổi bật
      expect(find.byKey(const ValueKey('forecast-shortfall')), findsOneWidget);
      expect(find.text('264.000.000 ₫'), findsOneWidget);
      expect(find.text('10.000.000 ₫'), findsOneWidget);
      // gợi ý kéo dài thời hạn: tiêu đề, câu giải thích và nút tạo mục tiêu với hạn mới
      expect(find.byKey(const ValueKey('agent-suggestion-title')), findsOneWidget);
      expect(find.text('Nếu kéo dài lên 5 năm thì mỗi tháng cần góp 8.333.334 đồng.'), findsOneWidget);
      expect(find.text('Tạo mục tiêu 5 năm · góp 8.333.334 đồng/tháng'), findsOneWidget);
      // con số trong câu chữ được làm nổi (đậm)
      final rich = tester.widgetList<RichText>(find.byType(RichText)).where((r) => r.text.toPlainText().startsWith('Mục tiêu 600.000.000')).single;
      final bold = <String>[];
      rich.text.visitChildren((span) {
        if (span is TextSpan && span.style?.fontWeight == FontWeight.w800 && span.text != null) bold.add(span.text!);
        return true;
      });
      expect(bold, containsAll(['600.000.000 đồng', '24 tháng']));

      await tester.tap(find.byKey(const ValueKey('agent-why')));
      await tester.pumpAndSettle();

      expect(find.text('Giá cả nói chung tăng khoảng 3,31% mỗi năm'), findsOneWidget);
      expect(find.textContaining('verdict'), findsNothing, reason: 'mã kết luận kỹ thuật đã thành nhãn ở đầu thẻ');
      expect(find.textContaining('general_price_growth'), findsNothing);
    });

    testWidgets('bấm Đặt hạn mức: gọi hàm đặt hạn mức rồi hiện "Đã đặt"; thẻ wait_until có nút "Nhắc tôi"', (tester) async {
      await pump(tester, _answeredJson);

      expect(find.byKey(const ValueKey('agent-action-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('agent-action-1')), findsOneWidget);
      expect(find.text('Nhắc tôi'), findsOneWidget);
      expect(find.textContaining('Nên đợi'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('agent-action-0')));
      await tester.pumpAndSettle();

      expect(limits, [('food', BigInt.from(3000000))]);
      expect(find.text('Đã đặt'), findsOneWidget);
      expect(find.byKey(const ValueKey('agent-action-0')), findsNothing);
    });

    testWidgets('đánh giá mục tiêu: hai con số chính to rõ (cần góp / dành được, % thu nhập), không còn đoạn văn dài; phương án gọn, không lặp số tiền; ghi chú sơ bộ chỉ một lần', (tester) async {
      Map<String, dynamic> ev(String id, int? value, String text) =>
          {'id': id, 'key': id, 'valueVnd': value, 'text': text, 'unit': value == null ? 'label' : 'VND', 'source': 'estimated', 'asOf': '2026-11-19T10:00:00+07:00', 'confidence': 0.5};
      final goal = {
        'status': 'answered',
        'message': null,
        'claims': [{'text': 'ĐOẠN VĂN DÀI KHÔNG ĐƯỢC HIỆN', 'evidenceIds': ['plan_required']}],
        'evidence': [
          ev('goal_target', 500000000, 'Số tiền mục tiêu'),
          ev('plan_required', 13513514, 'Cần góp mỗi tháng'),
          ev('income_declared', 10000000, 'Thu nhập đã khai'),
          ev('capacity_base', 10000000, 'Khả năng góp'),
          ev('prelim_note', null, 'Chỉ để tham khảo: mới dựa trên thu nhập bạn khai. Ghi chép chi tiêu thật (≥ 3 tháng) để mình tính chính xác hơn.'),
        ],
        'verdict': 'infeasible',
        'suggestedActions': [
          {'kind': 'change_goal_deadline', 'title': 'Kéo dài thành 4 năm 1 tháng · góp 10.204.082 đồng/tháng', 'amountVnd': 10204082, 'date': '2030-12-19', 'targetId': 'g1'},
        ],
      };
      await pump(tester, goal);

      expect(find.text('Khó đạt'), findsOneWidget);
      expect(find.text('13.513.514 ₫'), findsOneWidget);
      expect(find.text('bằng 135% thu nhập bạn khai'), findsOneWidget);
      expect(find.text('10.000.000 ₫'), findsOneWidget);
      expect(find.textContaining('ĐOẠN VĂN DÀI'), findsNothing);
      expect(find.text('Kéo dài thành 4 năm 1 tháng · góp 10.204.082 đồng/tháng'), findsOneWidget, reason: 'tiêu đề nguyên văn, không ghép thêm số tiền/ngày');
      expect(find.textContaining('10.204.082 ₫'), findsNothing);
      expect(find.text('Nếu muốn dễ thở hơn'), findsOneWidget);
      expect(find.byKey(const ValueKey('agent-preliminary-note')), findsOneWidget);
      expect(find.textContaining('Dải dự báo, chỉ để tham khảo'), findsNothing, reason: 'ghi chú sơ bộ đã nói rồi: không lặp lại');
    });

    testWidgets('ước tính sơ bộ: ghi chú "chỉ để tham khảo" của backend hiện cố định dưới thẻ; số liệu dựa trên dữ liệu thật thì không có ghi chú', (tester) async {
      final prelim = {
        ..._answeredJson,
        'evidence': [
          ...(_answeredJson['evidence'] as List),
          {
            'id': 'prelim_note',
            'key': 'goal_plan_preliminary',
            'valueVnd': null,
            'text': 'Số liệu này chỉ để tham khảo: mình mới phân tích dựa trên thu nhập bạn đã khai, chưa có chi tiêu thực tế.',
            'unit': 'label',
            'source': 'estimated',
            'asOf': '2026-11-19T10:00:00+07:00',
            'confidence': 0.2,
          },
        ],
      };
      await pump(tester, prelim);
      expect(find.byKey(const ValueKey('agent-preliminary-note')), findsOneWidget);
      expect(find.textContaining('chưa có chi tiêu thực tế'), findsOneWidget);

      await pump(tester, _answeredJson);
      expect(find.byKey(const ValueKey('agent-preliminary-note')), findsNothing);
    });

    testWidgets('chú thích "Dải dự báo" chỉ có ở câu đánh giá có kết luận; câu số liệu hay kiến thức thì không', (tester) async {
      await pump(tester, _answeredJson);
      expect(find.textContaining('Dải dự báo, chỉ để tham khảo'), findsOneWidget);

      await pump(tester, {..._answeredJson, 'verdict': null});
      expect(find.textContaining('Dải dự báo'), findsNothing);
      expect(find.textContaining('không đưa lời khuyên đầu tư'), findsOneWidget);
    });

    testWidgets('thẻ xác nhận dùng chung: xóa thì nút là "Xóa", trả nợ thì nút là "Ghi lần trả"', (tester) async {
      Future<void> pumpConfirm(String operation, String question) async {
        final item = ChatReply.fromJson({
          'action': 'item',
          'item': {'kind': 'loan', 'amountCents': 500000, 'name': 'An', 'operation': operation},
        }).item!;
        final c = controller(_Repo(_answeredJson));
        await tester.pumpWidget(ProviderScope(
          key: UniqueKey(),
          overrides: [assistantControllerProvider.overrideWith((ref) => c)],
          child: MaterialApp(home: Scaffold(body: ItemCardView(card: ItemCard(1, item, status: ItemCardStatus.needsConfirm, question: question)))),
        ));
        await tester.pumpAndSettle();
      }

      await pumpConfirm('delete_named', 'Xóa ngân sách Ăn uống?');
      expect(find.widgetWithText(FilledButton, 'Xóa'), findsOneWidget);
      expect(find.text('Ghi lần trả'), findsNothing);

      await pumpConfirm('repay', 'Bạn An trả bạn 500.000 ₫. Ghi lần trả này?');
      expect(find.widgetWithText(FilledButton, 'Ghi lần trả'), findsOneWidget);

      // thử trên điện thoại 03/12: thẻ góp tiền vào mục tiêu từng hiện nút "Ghi lần trả"
      await pumpConfirm('contribute_named', 'Góp 500.000 ₫ vào mục tiêu "Mua laptop"?');
      expect(find.widgetWithText(FilledButton, 'Góp'), findsOneWidget);
      expect(find.text('Ghi lần trả'), findsNothing);
    });

    testWidgets('không có câu trả lời (từ chối, hỏi lại, thiếu dữ liệu): chỉ hiện lời nhắn của backend', (tester) async {
      for (final status in ['refused', 'clarify', 'insufficient_data']) {
        await pump(tester, {'status': status, 'message': 'Lời nhắn của $status', 'claims': [], 'evidence': [], 'suggestedActions': []});

        expect(find.text('Lời nhắn của $status'), findsOneWidget);
        expect(find.byKey(const ValueKey('agent-verdict')), findsNothing);
        expect(find.byKey(const ValueKey('agent-why')), findsNothing);
      }
    });
  });

  group('thẻ có tên mục tiêu và thẻ trả nợ', () {
    Future<(AssistantController, int)> asked(List<Map<String, dynamic>> actions) async {
      final c = controller(_Repo({..._answeredJson, 'suggestedActions': actions}));
      await c.send('Tôi đủ sống mấy tháng nếu mất việc?');
      return (c, c.state.messages.whereType<AgentCard>().single.id);
    }

    test('create_goal có name thì tạo mục tiêu đúng tên', () async {
      final (c, id) = await asked([
        {'kind': 'create_goal', 'title': 'Tạo quỹ khẩn cấp', 'amountVnd': 30000000, 'date': '2027-12-03', 'name': 'Quỹ khẩn cấp'},
      ]);

      await c.applyAgentAction(id, 0);

      expect(createdGoals.single.$1, 'Quỹ khẩn cấp');
    });

    test('create_goal không name giữ tên mặc định', () async {
      final (c, id) = await asked([
        {'kind': 'create_goal', 'title': 'Tạo mục tiêu', 'amountVnd': 30000000, 'date': '2027-12-03'},
      ]);

      await c.applyAgentAction(id, 0);

      expect(createdGoals.single.$1, 'Mục tiêu tiết kiệm');
    });

    test('repay_loan mở đúng khoản vay và nút vẫn bấm lại được', () async {
      final (c, id) = await asked([
        {'kind': 'repay_loan', 'title': 'Ghi trả khoản nợ còn 1.000.000 đ', 'amountVnd': 1000000, 'targetId': 'loan-7'},
      ]);

      await c.applyAgentAction(id, 0);

      expect(openedLoans, ['loan-7']);
      expect(c.state.messages.whereType<AgentCard>().single.applied, isEmpty);
    });
  });

  group('gói kế hoạch', () {
    Map<String, dynamic> planJson(List<int> indexes) => {
          ..._answeredJson,
          'suggestedActions': [
            {'kind': 'create_goal', 'title': 'Tạo mục tiêu 3 năm', 'amountVnd': 600000000, 'date': '2029-12-03'},
            {'kind': 'set_budget_limit', 'title': 'Đặt hạn mức Ăn uống', 'amountVnd': 2700000, 'categorySlug': 'food', 'categoryName': 'Ăn uống'},
          ],
          'bundles': [
            {'title': 'Áp dụng cả kế hoạch: tạo mục tiêu và đặt hạn mức', 'actionIndexes': indexes},
          ],
        };

    Future<(AssistantController, int)> asked(List<int> indexes) async {
      final c = controller(_Repo(planJson(indexes)));
      await c.send('Mua xe 600 triệu trong 3 năm được không?');
      return (c, c.state.messages.whereType<AgentCard>().single.id);
    }

    AgentCard card(AssistantController c) => c.state.messages.whereType<AgentCard>().single;

    test('đọc gói từ phản hồi', () {
      final a = AgentAnswer.fromJson(planJson([0, 1]));

      expect(a.bundles.single.title, 'Áp dụng cả kế hoạch: tạo mục tiêu và đặt hạn mức');
      expect(a.bundles.single.actionIndexes, [0, 1]);
      expect(AgentAnswer.fromJson(_answeredJson).bundles, isEmpty);
    });

    test('gói chạy lần lượt và đánh dấu mọi nút đã áp dụng', () async {
      final (c, id) = await asked([0, 1]);
      expect(c.bundleAvailable(card(c), 0), isTrue);

      await c.applyAgentBundle(id, 0);

      expect(createdGoals, hasLength(1));
      expect(limits, [('food', BigInt.from(2700000))]);
      expect(card(c).applied, {0, 1});
      expect(card(c).appliedBundles, {0});
    });

    test('bước 2 lỗi thì hoàn tác bước 1, báo lý do, không nút nào bị đánh dấu', () async {
      final (c, id) = await asked([0, 1]);
      limitFails = StateError('Bạn chưa có nhóm này');

      await c.applyAgentBundle(id, 0);

      expect(undoLog, ['deleteGoal:goal-1']);
      expect(card(c).applied, isEmpty);
      expect(card(c).appliedBundles, isEmpty);
      expect(card(c).error, contains('Bạn chưa có nhóm này'));
    });

    test('hoàn tác cả gói chạy ngược thứ tự', () async {
      final (c, id) = await asked([0, 1]);
      await c.applyAgentBundle(id, 0);

      await c.undoAgentBundle(id, 0);

      expect(undoLog, ['limit:food', 'deleteGoal:goal-1']);
      expect(card(c).applied, isEmpty);
      expect(card(c).appliedBundles, isEmpty);
    });

    test('chỉ số ngoài danh sách thì không có nút gói; nút lẻ vẫn bấm được', () async {
      final (c, id) = await asked([0, 5]);

      expect(c.bundleAvailable(card(c), 0), isFalse);
      await c.applyAgentBundle(id, 0);
      expect(createdGoals, isEmpty);
      await c.applyAgentAction(id, 1);
      expect(limits, hasLength(1));
    });

    test('một nút của gói đã bấm lẻ thì không còn nút gói', () async {
      final (c, id) = await asked([0, 1]);
      await c.applyAgentAction(id, 0);

      expect(c.bundleAvailable(card(c), 0), isFalse);
    });
  });

  group('Hoàn tác nút lẻ', () {
    final actions = [
      {'kind': 'set_budget_limit', 'title': 'Đặt hạn mức Ăn uống', 'amountVnd': 2700000, 'categorySlug': 'food', 'categoryName': 'Ăn uống'},
      {'kind': 'change_goal_deadline', 'title': 'Kéo dài thành 3 năm', 'amountVnd': 1000000, 'date': '2029-12-03', 'targetId': 'goal-9'},
      {'kind': 'create_goal', 'title': 'Tạo mục tiêu', 'amountVnd': 600000000, 'date': '2029-12-03'},
    ];

    Future<(AssistantController, int)> asked() async {
      final c = controller(_Repo({..._answeredJson, 'suggestedActions': actions}));
      await c.send('Mua xe 600 triệu trong 3 năm được không?');
      return (c, c.state.messages.whereType<AgentCard>().single.id);
    }

    AgentCard card(AssistantController c) => c.state.messages.whereType<AgentCard>().single;

    test('đặt hạn mức xong có thể hoàn tác: trả hạn mức cũ, nút Đặt hạn mức bấm lại được', () async {
      final (c, id) = await asked();
      expect(c.canUndoAction(card(c), 0), isFalse);

      await c.applyAgentAction(id, 0);
      expect(c.canUndoAction(card(c), 0), isTrue);

      await c.undoAgentAction(id, 0);
      expect(undoLog, ['limit:food']);
      expect(card(c).applied, isEmpty);
      expect(c.canUndoAction(card(c), 0), isFalse);

      await c.applyAgentAction(id, 0);
      expect(limits, hasLength(2));
    });

    test('đổi hạn xong có thể hoàn tác', () async {
      final (c, id) = await asked();
      await c.applyAgentAction(id, 1);

      await c.undoAgentAction(id, 1);

      expect(undoLog, ['deadline:goal-9']);
      expect(card(c).applied, isEmpty);
    });

    test('tạo mục tiêu chỉ có Hoàn tác trên thẻ mục tiêu riêng, không nhân đôi nút trên thẻ agent', () async {
      final (c, id) = await asked();
      await c.applyAgentAction(id, 2);

      expect(c.canUndoAction(card(c), 2), isFalse);
    });

    test('hoàn tác lỗi thì giữ trạng thái đã áp dụng và báo lý do', () async {
      final (c, id) = await asked();
      await c.applyAgentAction(id, 0);
      undoFails = true;

      await c.undoAgentAction(id, 0);

      expect(card(c).applied, {0});
      expect(card(c).error, contains('không hoàn tác được'));
      expect(c.canUndoAction(card(c), 0), isTrue);
    });

    testWidgets('trên màn hình: bấm Đặt hạn mức thì hiện "Hoàn tác"; bấm Hoàn tác thì nút Đặt hạn mức hiện lại', (tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final (c, _) = await asked();
      await tester.pumpWidget(ProviderScope(
        overrides: [assistantControllerProvider.overrideWith((ref) => c)],
        child: Consumer(builder: (context, ref, _) {
          final card = ref.watch(assistantControllerProvider).messages.whereType<AgentCard>().single;
          return MaterialApp(home: Scaffold(body: SingleChildScrollView(child: AgentCardView(card: card))));
        }),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('agent-action-undo-0')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('agent-action-0')));
      await tester.pumpAndSettle();
      expect(find.text('Đã đặt'), findsOneWidget);
      expect(find.byKey(const ValueKey('agent-action-undo-0')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('agent-action-undo-0')));
      await tester.pumpAndSettle();
      expect(find.text('Đã đặt'), findsNothing);
      expect(find.byKey(const ValueKey('agent-action-0')), findsOneWidget);
    });

    test('nút trong gói không có Hoàn tác lẻ (đã có Hoàn tác cả gói)', () async {
      final c = controller(_Repo({
        ..._answeredJson,
        'suggestedActions': actions.take(2).toList(),
        'bundles': [
          {'title': 'Gói', 'actionIndexes': [0, 1]},
        ],
      }));
      await c.send('Mua xe 600 triệu trong 3 năm được không?');
      final id = c.state.messages.whereType<AgentCard>().single.id;

      await c.applyAgentBundle(id, 0);

      expect(c.canUndoAction(card(c), 0), isFalse);
    });
  });
}
