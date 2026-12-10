import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/friendship.dart';
import '../models/profile.dart';

class FriendsRepository {
  FriendsRepository(this._client);

  final SupabaseClient _client;

  String get _uid => _client.auth.currentUser!.id;

  Future<List<FriendModel>> listFriends() async {
    final rows = await _client
        .from('friend_overview')
        .select()
        .order('display_name', ascending: true);
    return (rows as List)
        .map(
          (row) => FriendModel.fromMap(Map<String, dynamic>.from(row as Map)),
        )
        .toList();
  }

  Future<List<FriendRequestModel>> listRequests() async {
    final rows = await _client
        .from('friendships')
        .select('id, requester_id, addressee_id, status, created_at')
        .eq('status', 'pending')
        .or('requester_id.eq.$_uid,addressee_id.eq.$_uid')
        .order('created_at', ascending: false);

    final list = (rows as List).cast<Map<String, dynamic>>();
    if (list.isEmpty) return const [];

    final otherIds = list
        .map(
          (row) => row['requester_id'] == _uid
              ? row['addressee_id'] as String
              : row['requester_id'] as String,
        )
        .toSet()
        .toList();
    final profiles = await _client
        .from('profiles')
        .select()
        .inFilter('id', otherIds);
    final byId = <String, Profile>{
      for (final row in (profiles as List))
        (row as Map<String, dynamic>)['id'] as String: Profile.fromMap(
          Map<String, dynamic>.from(row),
        ),
    };

    return list.map((row) {
      final incoming = row['addressee_id'] == _uid;
      final otherId = incoming
          ? row['requester_id'] as String
          : row['addressee_id'] as String;
      return FriendRequestModel.fromMap({
        ...row,
        'profile': byId[otherId]?.toMap(),
      }, currentUserId: _uid);
    }).toList();
  }

  Future<List<PersonSearchResult>> search(String term) async {
    final query = term.trim();
    if (query.length < 2) return const [];
    final rows = await _client.rpc('search_people', params: {'p_term': query});
    return (rows as List)
        .map(
          (row) =>
              PersonSearchResult.fromMap(Map<String, dynamic>.from(row as Map)),
        )
        .toList();
  }

  Future<void> sendRequest(String userId) async {
    await _client.rpc('send_friend_request', params: {'p_target': userId});
  }

  Future<void> respond(String friendshipId, {required bool accept}) async {
    await _client.rpc(
      'respond_friend_request',
      params: {'p_friendship': friendshipId, 'p_accept': accept},
    );
  }

  Future<void> removeFriend(String friendshipId) async {
    await _client.from('friendships').delete().eq('id', friendshipId);
  }

  Future<void> setFavorite(String friendId, {required bool favorite}) async {
    if (favorite) {
      await _client.from('friend_favorites').upsert({
        'owner_id': _uid,
        'friend_id': friendId,
      });
    } else {
      await _client
          .from('friend_favorites')
          .delete()
          .eq('owner_id', _uid)
          .eq('friend_id', friendId);
    }
  }

  Future<Profile?> fetchProfile(String id) async {
    final row = await _client
        .from('profiles')
        .select()
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : Profile.fromMap(Map<String, dynamic>.from(row));
  }
}
