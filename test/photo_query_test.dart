import 'package:flutter_test/flutter_test.dart';
import 'package:pictalk/data/models/photo_query.dart';

void main() {
  group('PhotoQuery', () {
    test('equality and hashCode use every field', () {
      final from = DateTime.utc(2026, 1, 1);
      final a = PhotoQuery(
        conversationId: 'conv-1',
        senderId: 'user-1',
        from: from,
        pageSize: 24,
      );
      final b = PhotoQuery(
        conversationId: 'conv-1',
        senderId: 'user-1',
        from: from,
        pageSize: 24,
      );

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect({a, b}.length, 1);

      expect(a, isNot(a.copyWith(conversationId: 'conv-2')));
      expect(a, isNot(a.copyWith(senderId: 'user-2')));
      expect(a, isNot(a.copyWith(from: DateTime.utc(2026, 1, 2))));
      expect(a, isNot(a.copyWith(pageSize: 8)));
    });

    test('copyWith keeps existing values and clears on request', () {
      final query = PhotoQuery(
        conversationId: 'conv-1',
        senderId: 'user-1',
        from: DateTime.utc(2026, 1, 1),
        pageSize: 12,
      );

      final cleared = query.copyWith(
        clearConversation: true,
        clearSender: true,
        clearFrom: true,
      );

      expect(cleared.conversationId, isNull);
      expect(cleared.senderId, isNull);
      expect(cleared.from, isNull);
      expect(cleared.pageSize, 12);
    });

    test('toJson exposes a reproducible key', () {
      final from = DateTime.utc(2026, 2, 3, 4, 5);
      final query = PhotoQuery(
        conversationId: 'conv-1',
        senderId: 'user-1',
        from: from,
        pageSize: 8,
      );

      expect(query.toJson(), {
        'conversationId': 'conv-1',
        'senderId': 'user-1',
        'from': from.toIso8601String(),
        'pageSize': 8,
      });
      expect(query.toString(), contains('conv-1'));
    });

    test('shared constants keep their page sizes', () {
      expect(PhotoQuery.dashboard.pageSize, 8);
      expect(PhotoQuery.memories.pageSize, 24);
      expect(PhotoQuery().pageSize, 12);
      expect(PhotoQuery.dashboard.conversationId, isNull);
      expect(PhotoQuery.dashboard.senderId, isNull);
      expect(PhotoQuery.dashboard.from, isNull);
    });
  });
}
