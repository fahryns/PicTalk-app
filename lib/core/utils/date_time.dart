import 'package:intl/intl.dart';

/// Small, dependency-free relative time helpers used across cards and chats.
String timeAgo(DateTime? value, {DateTime? now}) {
  if (value == null) return '';
  final local = value.toLocal();
  final current = (now ?? DateTime.now()).toLocal();
  final diff = current.difference(local);

  if (diff.isNegative) return 'just now';
  if (diff.inSeconds < 45) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  if (diff.inDays < 7) return '${diff.inDays}d';
  if (diff.inDays < 365) return DateFormat('d MMM').format(local);
  return DateFormat('d MMM yyyy').format(local);
}

String shortTime(DateTime? value) {
  if (value == null) return '';
  return DateFormat('HH:mm').format(value.toLocal());
}

String dayLabel(DateTime value) {
  final local = value.toLocal();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(local.year, local.month, local.day);
  final difference = today.difference(day).inDays;
  if (difference == 0) return 'Today';
  if (difference == 1) return 'Yesterday';
  if (difference < 7) return DateFormat('EEEE').format(local);
  return DateFormat('d MMMM yyyy').format(local);
}

String initialsFor(String name) {
  final words = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .toList();
  if (words.isEmpty) return '?';
  if (words.length == 1) {
    final word = words.first;
    return word.substring(0, word.length >= 2 ? 2 : 1).toUpperCase();
  }
  return '${words.first[0]}${words.last[0]}'.toUpperCase();
}

bool isOnlineAt(
  DateTime? lastSeen, {
  Duration window = const Duration(minutes: 5),
}) {
  if (lastSeen == null) return false;
  return DateTime.now().difference(lastSeen.toLocal()) < window;
}

String presenceLabel(
  DateTime? lastSeen, {
  Duration window = const Duration(minutes: 5),
}) {
  if (isOnlineAt(lastSeen, window: window)) return 'Online now';
  final ago = timeAgo(lastSeen);
  return ago.isEmpty ? 'Offline' : 'Active $ago ago';
}

String monthKey(DateTime value) => DateFormat('yyyy-MM').format(value);
