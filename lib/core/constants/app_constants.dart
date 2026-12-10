class AppConstants {
  const AppConstants._();

  static const String photosBucket = 'photos';
  static const String avatarsBucket = 'avatars';

  static const int pageSize = 12;
  static const int feedPreviewLimit = 8;
  static const int maxCaptionLength = 300;
  static const int maxCommentLength = 500;
  static const int signedUrlExpirySeconds = 60 * 60 * 3;

  static const List<String> reactionEmojis = ['❤️', '😂', '🔥', '😍', '👏'];

  static const Duration onlineWindow = Duration(minutes: 5);
}
