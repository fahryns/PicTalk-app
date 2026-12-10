String? validateEmail(String? value) {
  final email = value?.trim() ?? '';
  if (email.isEmpty) return 'Enter your email address.';
  final pattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  if (!pattern.hasMatch(email)) return 'Enter a valid email address.';
  return null;
}

String? validatePassword(String? value) {
  final password = value ?? '';
  if (password.isEmpty) return 'Enter a password.';
  // Keep this wording in sync with the server-side GoTrue minimum length.
  if (password.length < 8) return 'Minimal 8 karakter';
  return null;
}

String? validateUsername(String? value) {
  final username = value?.trim().toLowerCase() ?? '';
  if (username.isEmpty) return 'Choose a username.';
  if (username.length < 2) return 'Username must be at least 2 characters.';
  if (username.length > 24) return 'Use 24 characters or fewer.';
  if (!RegExp(r'^[a-z0-9._]+$').hasMatch(username)) {
    return 'Use letters, numbers, dots or underscores only.';
  }
  if (RegExp(r'^[._]|[._]$').hasMatch(username)) {
    return 'Start and end with a letter or number.';
  }
  return null;
}

String? validateDisplayName(String? value) {
  final name = value?.trim() ?? '';
  if (name.length < 2) return 'Enter your name.';
  if (name.length > 40) return 'Use 40 characters or fewer.';
  return null;
}

String? validateCaption(String? value) {
  if ((value?.length ?? 0) > 300) return 'Keep captions under 300 characters.';
  return null;
}

String? validateGroupName(String? value) {
  final name = value?.trim() ?? '';
  if (name.length < 2) return 'Give your group a name.';
  if (name.length > 50) return 'Use 50 characters or fewer.';
  return null;
}
