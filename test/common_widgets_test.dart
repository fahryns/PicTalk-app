import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pictalk/core/theme/app_theme.dart';
import 'package:pictalk/widgets/common.dart';

Widget _host(Widget child) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(body: child),
  );
}

void main() {
  group('EmptyState', () {
    testWidgets('renders its title, message and icon', (tester) async {
      await tester.pumpWidget(
        _host(
          const EmptyState(
            icon: Icons.photo_library_rounded,
            title: 'No photos yet',
            message: 'Share your first PAP.',
          ),
        ),
      );

      expect(find.text('No photos yet'), findsOneWidget);
      expect(find.text('Share your first PAP.'), findsOneWidget);
      expect(find.byIcon(Icons.photo_library_rounded), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets('runs the action when both label and callback exist', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          EmptyState(
            icon: Icons.person_add_rounded,
            title: 'No friends',
            message: 'Search for someone.',
            actionLabel: 'Find friends',
            onAction: () => taps++,
          ),
        ),
      );

      await tester.tap(find.text('Find friends'));
      expect(taps, 1);
    });

    testWidgets('hides the action when the callback is missing', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const EmptyState(
            icon: Icons.photo_library_rounded,
            title: 'Empty',
            message: 'Nothing here.',
            actionLabel: 'Retry',
          ),
        ),
      );

      expect(find.text('Retry'), findsNothing);
    });
  });

  group('ErrorState', () {
    testWidgets('shows the error and invokes retry', (tester) async {
      var retries = 0;
      await tester.pumpWidget(
        _host(
          ErrorState(error: 'Network unreachable', onRetry: () => retries++),
        ),
      );

      expect(find.text('Could not load this'), findsOneWidget);
      expect(
        find.text('Network unreachable Check your connection and try again.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Try again'));
      expect(retries, 1);
    });

    testWidgets('omits the retry button when there is no callback', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const ErrorState(error: null)));

      expect(
        find.text('Something went wrong. Check your connection and try again.'),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsNothing);
    });
  });

  group('confirmAction', () {
    testWidgets('resolves true on confirm and false on cancel', (tester) async {
      bool? confirmed;
      bool? cancelled;

      Future<void> open(
        ValueChanged<bool?> record, {
        required String confirmLabel,
      }) async {
        await tester.pumpWidget(
          _host(
            Builder(
              builder: (context) => FilledButton(
                onPressed: () async {
                  record(
                    await confirmAction(
                      context,
                      title: 'Leave group?',
                      message: 'You will stop receiving its photos.',
                      confirmLabel: confirmLabel,
                      destructive: true,
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(find.text('Leave group?'), findsOneWidget);
      }

      await open((value) => confirmed = value, confirmLabel: 'Leave');
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(confirmed, isTrue);

      await open((value) => cancelled = value, confirmLabel: 'Leave');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(cancelled, isFalse);
    });
  });
}
