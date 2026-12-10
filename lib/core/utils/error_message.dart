import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Translates backend and network failures into copy a person can act on.
String friendlyError(Object? error) {
  if (error == null) return 'Something went wrong. Please try again.';

  if (error is AuthException) {
    return error.message;
  }
  if (error is PostgrestException) {
    final message = error.message;
    if (message.contains('duplicate key')) {
      return 'That already exists. Try a different value.';
    }
    if (message.contains('violates row-level security')) {
      return 'You do not have permission to do that.';
    }
    if (message.contains('Invalid login credentials')) {
      return 'The email or password is incorrect.';
    }
    if (message.startsWith('P0001:')) {
      return message.replaceFirst('P0001:', '').trim();
    }
    return message;
  }
  if (error is StorageException) {
    return error.message;
  }
  if (error is StateError) return error.message;

  final text = error.toString();
  if (text.contains('SocketException') ||
      text.contains('ClientException') ||
      text.contains('Failed host lookup') ||
      text.contains('timed out')) {
    return 'You appear to be offline. Check your connection.';
  }
  if (text.contains('AuthException')) {
    return text.replaceFirst('AuthException(message: ', '').replaceAll(')', '');
  }
  if (text.length > 220) return 'Something went wrong. Please try again.';
  return text.replaceFirst('Exception: ', '');
}

void showErrorSnack(BuildContext context, Object? error) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(friendlyError(error))));
}

void showInfoSnack(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
