import 'package:flutter_test/flutter_test.dart';
import 'package:pictalk/core/utils/validators.dart';

void main() {
  group('validateEmail', () {
    test('requires a value', () {
      expect(validateEmail(null), 'Enter your email address.');
      expect(validateEmail('   '), 'Enter your email address.');
    });

    test('rejects malformed addresses', () {
      expect(validateEmail('nope'), isNotNull);
      expect(validateEmail('a@b'), isNotNull);
      expect(validateEmail('a b@c.com'), isNotNull);
      expect(validateEmail('@c.com'), isNotNull);
    });

    test('accepts valid addresses and trims whitespace', () {
      expect(validateEmail('friend@pictalk.app'), isNull);
      expect(validateEmail('  friend@pictalk.app  '), isNull);
      expect(validateEmail('a.b+tag@sub.domain.co'), isNull);
    });
  });

  group('validatePassword', () {
    test('requires a value', () {
      expect(validatePassword(null), 'Enter a password.');
      expect(validatePassword(''), 'Enter a password.');
    });

    test('requires at least eight characters', () {
      expect(validatePassword('1234567'), 'Minimal 8 karakter');
      expect(validatePassword('12345678'), isNull);
    });
  });

  group('validateUsername', () {
    test('requires a value and minimum length', () {
      expect(validateUsername(null), 'Choose a username.');
      expect(validateUsername('a'), 'Username must be at least 2 characters.');
      expect(validateUsername('ab'), isNull);
    });

    test('caps the length at 24 characters', () {
      expect(validateUsername('a' * 25), 'Use 24 characters or fewer.');
      expect(validateUsername('a' * 24), isNull);
    });

    test('only allows letters, numbers, dots and underscores', () {
      expect(validateUsername('bad name'), isNotNull);
      expect(validateUsername('bad-name'), isNotNull);
      expect(validateUsername('emoji😀'), isNotNull);
    });

    test('must start and end with a letter or number', () {
      expect(
        validateUsername('.start'),
        'Start and end with a letter or number.',
      );
      expect(
        validateUsername('_start'),
        'Start and end with a letter or number.',
      );
      expect(
        validateUsername('end.'),
        'Start and end with a letter or number.',
      );
      expect(
        validateUsername('end_'),
        'Start and end with a letter or number.',
      );
    });

    test('normalises case and accepts dotted names', () {
      expect(validateUsername('  Pic.Talk_01  '), isNull);
    });
  });

  group('validateDisplayName', () {
    test('requires at least two characters after trimming', () {
      expect(validateDisplayName(null), 'Enter your name.');
      expect(validateDisplayName(' a '), 'Enter your name.');
      expect(validateDisplayName('Al'), isNull);
    });

    test('caps the length at 40 characters', () {
      expect(validateDisplayName('a' * 41), 'Use 40 characters or fewer.');
      expect(validateDisplayName('a' * 40), isNull);
    });
  });

  group('validateCaption', () {
    test('allows empty and exactly 300 characters', () {
      expect(validateCaption(null), isNull);
      expect(validateCaption(''), isNull);
      expect(validateCaption('a' * 300), isNull);
    });

    test('rejects more than 300 characters', () {
      expect(validateCaption('a' * 301), 'Keep captions under 300 characters.');
    });
  });

  group('validateGroupName', () {
    test('requires two characters after trimming', () {
      expect(validateGroupName(null), 'Give your group a name.');
      expect(validateGroupName(' a '), 'Give your group a name.');
      expect(validateGroupName('OK'), isNull);
    });

    test('caps the length at 50 characters', () {
      expect(validateGroupName('a' * 51), 'Use 50 characters or fewer.');
      expect(validateGroupName('a' * 50), isNull);
    });
  });
}
