import 'package:flutter_riverpod/flutter_riverpod.dart';

class RevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

/// Lets a full-screen flow temporarily hide the bottom navigation while it owns
/// the screen (for example an avatar picker/crop or a blocking upload overlay).
class ShellBarVisibility extends Notifier<bool> {
  @override
  bool build() => true;

  void hide() => state = false;

  void show() => state = true;
}

final shellBarVisibleProvider = NotifierProvider<ShellBarVisibility, bool>(
  ShellBarVisibility.new,
);

final feedRevisionProvider = NotifierProvider<RevisionNotifier, int>(
  RevisionNotifier.new,
);
final friendsRevisionProvider = NotifierProvider<RevisionNotifier, int>(
  RevisionNotifier.new,
);
final conversationsRevisionProvider = NotifierProvider<RevisionNotifier, int>(
  RevisionNotifier.new,
);
final notificationsRevisionProvider = NotifierProvider<RevisionNotifier, int>(
  RevisionNotifier.new,
);
final widgetRevisionProvider = NotifierProvider<RevisionNotifier, int>(
  RevisionNotifier.new,
);
