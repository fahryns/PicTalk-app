import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/conversation.dart';
import '../services/media_service.dart';

class ConversationsRepository {
  ConversationsRepository(this._client, this._media);

  final SupabaseClient _client;
  final MediaService _media;

  String get _uid => _client.auth.currentUser!.id;

  Future<List<ConversationSummary>> list() async {
    final rows = await _client
        .from('conversation_overview')
        .select()
        .order('last_photo_at', ascending: false, nullsFirst: false)
        .order('created_at', ascending: false);

    final items = (rows as List)
        .map(
          (row) => ConversationSummary.fromMap(
            Map<String, dynamic>.from(row as Map),
          ),
        )
        .toList();
    return _withThumbs(items);
  }

  Future<List<ConversationSummary>> listGroups() async {
    final all = await list();
    return all.where((conversation) => conversation.isGroup).toList();
  }

  Future<ConversationSummary?> get(String id) async {
    final row = await _client
        .from('conversation_overview')
        .select()
        .eq('id', id)
        .maybeSingle();
    if (row == null) return null;
    final item = ConversationSummary.fromMap(Map<String, dynamic>.from(row));
    final withThumb = await _withThumbs([item]);
    return withThumb.first;
  }

  Future<List<ConversationSummary>> _withThumbs(
    List<ConversationSummary> items,
  ) async {
    final paths = items
        .map((item) => item.latestPhotoThumbPath)
        .whereType<String>()
        .toSet();
    final signed = await _media.signThumbs(paths);
    return items
        .map(
          (item) => item.copyWith(
            latestPhotoThumbUrl:
                signed[item.latestPhotoThumbPath] ?? item.latestPhotoThumbUrl,
          ),
        )
        .toList();
  }

  Future<String> openDirectConversation(String otherUserId) async {
    final id = await _client.rpc(
      'get_or_create_direct_conversation',
      params: {'p_other': otherUserId},
    );
    return id as String;
  }

  Future<String> createGroup({
    required String name,
    required List<String> memberIds,
  }) async {
    final id = await _client.rpc(
      'create_group',
      params: {'p_name': name, 'p_member_ids': memberIds},
    );
    return id as String;
  }

  Future<void> addMembers(String conversationId, List<String> memberIds) async {
    await _client.rpc(
      'add_group_members',
      params: {'p_conversation': conversationId, 'p_member_ids': memberIds},
    );
  }

  Future<void> removeMember(String conversationId, String memberId) async {
    await _client.rpc(
      'remove_group_member',
      params: {'p_conversation': conversationId, 'p_member': memberId},
    );
  }

  Future<void> leave(String conversationId) async {
    await _client.rpc(
      'leave_group',
      params: {'p_conversation': conversationId},
    );
  }

  Future<void> setRole(
    String conversationId,
    String memberId,
    MemberRole role,
  ) async {
    await _client.rpc(
      'set_group_member_role',
      params: {
        'p_conversation': conversationId,
        'p_member': memberId,
        'p_role': role.name,
      },
    );
  }

  Future<void> transferOwnership(String conversationId, String memberId) async {
    await _client.rpc(
      'transfer_group_ownership',
      params: {'p_conversation': conversationId, 'p_new_owner': memberId},
    );
  }

  Future<void> renameGroup(String conversationId, String name) async {
    await _client
        .from('conversations')
        .update({'name': name.trim()})
        .eq('id', conversationId);
  }

  Future<List<GroupMember>> members(String conversationId) async {
    final rows = await _client
        .from('conversation_members')
        .select('user_id, role, joined_at')
        .eq('conversation_id', conversationId)
        .order('joined_at', ascending: true);
    final list = (rows as List).cast<Map<String, dynamic>>();
    if (list.isEmpty) return const [];

    final profiles = await _client
        .from('profiles')
        .select()
        .inFilter('id', list.map((row) => row['user_id']).toList());
    final byId = <String, Map<String, dynamic>>{
      for (final row in (profiles as List))
        (row as Map<String, dynamic>)['id'] as String:
            Map<String, dynamic>.from(row),
    };

    return list
        .map(
          (row) =>
              GroupMember.fromMap({...row, 'profile': byId[row['user_id']]}),
        )
        .toList();
  }

  Future<void> markRead(String conversationId) async {
    await _client.rpc(
      'mark_conversation_read',
      params: {'p_conversation': conversationId},
    );
  }

  Future<int> totalUnread() async {
    final rows = await _client
        .from('conversation_overview')
        .select('unread_count');
    return (rows as List).fold<int>(
      0,
      (sum, row) =>
          sum +
          (((row as Map<String, dynamic>)['unread_count'] as num?)?.toInt() ??
              0),
    );
  }

  String get currentUserId => _uid;
}
