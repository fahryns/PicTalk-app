import 'json_utils.dart';

/// A reproducible feed query. Equality matters because it is used as a
/// Riverpod family key.
class PhotoQuery {
  const PhotoQuery({
    this.conversationId,
    this.senderId,
    this.from,
    this.pageSize = 12,
  });

  final String? conversationId;
  final String? senderId;
  final DateTime? from;
  final int pageSize;

  static const dashboard = PhotoQuery(pageSize: 8);
  static const memories = PhotoQuery(pageSize: 24);

  PhotoQuery copyWith({
    String? conversationId,
    String? senderId,
    DateTime? from,
    int? pageSize,
    bool clearConversation = false,
    bool clearSender = false,
    bool clearFrom = false,
  }) {
    return PhotoQuery(
      conversationId: clearConversation
          ? null
          : (conversationId ?? this.conversationId),
      senderId: clearSender ? null : (senderId ?? this.senderId),
      from: clearFrom ? null : (from ?? this.from),
      pageSize: pageSize ?? this.pageSize,
    );
  }

  Map<String, dynamic> toJson() => {
    'conversationId': conversationId,
    'senderId': senderId,
    'from': from?.toIso8601String(),
    'pageSize': pageSize,
  };

  @override
  bool operator ==(Object other) {
    return other is PhotoQuery &&
        other.conversationId == conversationId &&
        other.senderId == senderId &&
        other.from == from &&
        other.pageSize == pageSize;
  }

  @override
  int get hashCode => Object.hash(conversationId, senderId, from, pageSize);

  @override
  String toString() => 'PhotoQuery(${toJson()})';
}

class ReactionResult {
  const ReactionResult({this.myReaction, this.counts = const {}});

  final String? myReaction;
  final Map<String, int> counts;

  factory ReactionResult.fromRpc(Object? value) {
    if (value is! Map) return const ReactionResult();
    return ReactionResult(
      myReaction: value['my_reaction'] as String?,
      counts: parseCounts(value['counts']),
    );
  }
}
