import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/widgets/edit_sheet.dart';
import 'package:material_ui/material_ui.dart';

/// Behaviour tests for every Design System component (R-075, D-052):
/// each component is pumped in the light theme and its callbacks,
/// states and rendered content are asserted. The light/dark x fa/en
/// matrix lives in design_system_theme_matrix_test.dart; this file is
/// about what the components do.
void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    Brightness brightness = Brightness.light,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: brightness == Brightness.light
            ? LocketTheme.lightTheme
            : LocketTheme.darkTheme,
        darkTheme: LocketTheme.darkTheme,
        themeMode: brightness == Brightness.light
            ? ThemeMode.light
            : ThemeMode.dark,
        home: Scaffold(body: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('buttons', () {
    testWidgets('primary button calls onPressed and shows its label',
        (tester) async {
      var pressed = false;
      await pump(
        tester,
        LocketPrimaryButton(
          label: 'Save',
          onPressed: () => pressed = true,
        ),
      );
      expect(find.text('Save'), findsOneWidget);
      await tester.tap(find.text('Save'));
      expect(pressed, isTrue);
    });

    testWidgets('primary button with an icon renders the icon',
        (tester) async {
      await pump(
        tester,
        const LocketPrimaryButton(
          label: 'Add',
          icon: Icons.add,
          onPressed: null,
        ),
      );
      expect(find.byIcon(Icons.add), findsOneWidget);
      // Disabled: no crash, no callback.
      await tester.tap(find.text('Add'));
      await tester.pump();
    });

    testWidgets('secondary and text buttons call onPressed',
        (tester) async {
      var secondary = false;
      var text = false;
      await pump(
        tester,
        Column(
          children: [
            LocketSecondaryButton(
              label: 'Cancel',
              onPressed: () => secondary = true,
            ),
            LocketTextButton(
              label: 'Learn more',
              onPressed: () => text = true,
            ),
          ],
        ),
      );
      await tester.tap(find.text('Cancel'));
      await tester.tap(find.text('Learn more'));
      expect(secondary, isTrue);
      expect(text, isTrue);
    });

    testWidgets('danger button calls onPressed', (tester) async {
      var pressed = false;
      await pump(
        tester,
        LocketDangerButton(
          label: 'Delete',
          onPressed: () => pressed = true,
        ),
      );
      await tester.tap(find.text('Delete'));
      expect(pressed, isTrue);
    });

    testWidgets('enabled primary button is the teal fill in both themes',
        (tester) async {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        await pump(
          tester,
          LocketPrimaryButton(
            label: 'Add account',
            onPressed: () {},
          ),
          brightness: brightness,
        );
        final button = tester.widget<FilledButton>(
          find.byType(FilledButton),
        );
        // Light: deep teal fill; dark: light teal fill (D-052 — the
        // fill is theme-dependent so the label clears 4.5:1).
        expect(
          button.style?.backgroundColor?.resolve({}),
          LocketColors.scheme(brightness).primary,
          reason: 'primary fill in $brightness',
        );
      }
    });

    testWidgets('rounded primary button is pill-shaped', (tester) async {
      await pump(
        tester,
        LocketPrimaryButton(
          label: 'Add account',
          onPressed: () {},
          rounded: true,
        ),
      );
      final button = tester.widget<FilledButton>(
        find.byType(FilledButton),
      );
      final shape =
          button.style?.shape?.resolve({}) as RoundedRectangleBorder?;
      expect(shape, isNotNull);
      expect(
        (shape!.borderRadius as BorderRadius).topLeft.x,
        LocketRadii.full,
      );
    });
  });

  group('status pill', () {
    testWidgets('pill shows its label on a neutral container',
        (tester) async {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        await pump(
          tester,
          const LocketStatusPill(label: 'Active'),
          brightness: brightness,
        );
        expect(find.text('Active'), findsOneWidget);
        final pill = tester.widget<Container>(
          find.byWidgetPredicate(
            (widget) =>
                widget is Container &&
                widget.decoration is BoxDecoration &&
                (widget.decoration as BoxDecoration).color ==
                    LocketColors.scheme(brightness).surfaceContainerHigh,
          ),
        );
        expect(
          (pill.decoration as BoxDecoration).color,
          LocketColors.scheme(brightness).surfaceContainerHigh,
        );
        // Neutral pill text on its container, 4.5:1 or better in
        // both themes.
        expect(
          contrastRatio(
            LocketColors.scheme(brightness).onSurface,
            LocketColors.scheme(brightness).surfaceContainerHigh,
          ),
          greaterThanOrEqualTo(4.5),
        );
      }
    });
  });

  group('cards and list rows', () {
    testWidgets('card shows its child and calls onTap', (tester) async {
      var tapped = false;
      await pump(
        tester,
        LocketCard(
          onTap: () => tapped = true,
          child: const Text('Card content'),
        ),
      );
      expect(find.text('Card content'), findsOneWidget);
      await tester.tap(find.text('Card content'));
      expect(tapped, isTrue);
    });

    testWidgets('card is light with a subtle shadow and no border, no accent bar (R-123)',
        (tester) async {
      await pump(
        tester,
        const LocketCard(
          child: Text('Notebook card'),
        ),
      );
      expect(find.text('Notebook card'), findsOneWidget);
      // No 4 px accent bar anywhere in the card.
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Container && widget.color == LocketColors.cobalt,
        ),
        findsNothing,
      );
      final card = tester.widget<Material>(
        find.byWidgetPredicate(
          (widget) =>
              widget is Material &&
              widget.shape is RoundedRectangleBorder &&
              widget.color == LocketColorScheme.light.cardSurface,
        ),
      );
      // R-123: the card is lifted by a subtle shadow, not by a
      // tinted panel or a hairline edge — elevation 2, no border.
      expect(card.elevation, 2);
      final shape = card.shape as RoundedRectangleBorder;
      expect(shape.side, BorderSide.none);
    });

    testWidgets('list row shows title, subtitle, trailing and tap',
        (tester) async {
      var tapped = false;
      await pump(
        tester,
        LocketListRow(
          icon: Icons.settings_outlined,
          title: 'Settings',
          subtitle: 'Language, theme, lock',
          trailing: const Icon(Icons.chevron_right),
          onTap: () => tapped = true,
        ),
      );
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Language, theme, lock'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
      await tester.tap(find.text('Settings'));
      expect(tapped, isTrue);
    });

    testWidgets('list row icon tile is neutral', (tester) async {
      await pump(
        tester,
        const LocketListRow(
          icon: Icons.account_balance_outlined,
          title: 'Accounting',
        ),
      );
      final tile = tester.widget<Container>(
        find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.decoration is BoxDecoration &&
              (widget.decoration as BoxDecoration).color ==
                  LocketColorScheme.light.surfaceContainerHigh,
        ),
      );
      expect(
        (tile.decoration as BoxDecoration).color,
        LocketColorScheme.light.surfaceContainerHigh,
      );
    });
  });

  group('inputs', () {
    testWidgets('text field accepts typing and shows a validator error',
        (tester) async {
      final controller = TextEditingController();
      final formKey = GlobalKey<FormState>();
      await pump(
        tester,
        Form(
          key: formKey,
          child: LocketTextField(
            controller: controller,
            label: 'Name',
            hint: 'Enter a name',
            validator: (value) =>
                (value == null || value.isEmpty) ? 'Required' : null,
          ),
        ),
      );
      await tester.enterText(find.byType(TextFormField), 'Tejarat');
      expect(controller.text, 'Tejarat');
      expect(formKey.currentState!.validate(), isTrue);
      controller.clear();
      await tester.pump();
      expect(formKey.currentState!.validate(), isFalse);
      await tester.pump();
      expect(find.text('Required'), findsOneWidget);
    });

    testWidgets('search field clear button calls onClear', (tester) async {
      final controller = TextEditingController(text: 'gold');
      var cleared = false;
      await pump(
        tester,
        LocketSearchField(
          controller: controller,
          hint: 'Search assets',
          onClear: () => cleared = true,
        ),
      );
      expect(find.byIcon(Icons.search), findsOneWidget);
      await tester.tap(find.byIcon(Icons.clear));
      expect(cleared, isTrue);
    });
  });

  group('chips', () {
    testWidgets('chip reports selection and shows its label',
        (tester) async {
      var selected = false;
      await pump(
        tester,
        StatefulBuilder(
          builder: (context, setState) => LocketChip(
            label: 'Cash',
            selected: selected,
            onSelected: (value) => setState(() => selected = value),
          ),
        ),
      );
      expect(find.text('Cash'), findsOneWidget);
      await tester.tap(find.text('Cash'));
      await tester.pump();
      expect(selected, isTrue);
    });

    testWidgets('selected chip uses the neutral highest container',
        (tester) async {
      await pump(
        tester,
        const LocketChip(
          label: 'Notebook',
          selected: true,
        ),
      );
      final chip = tester.widget<ChoiceChip>(find.byType(ChoiceChip));
      expect(
        chip.selectedColor,
        LocketColorScheme.light.surfaceContainerHighest,
      );
    });
  });

  group('section headers', () {
    testWidgets('header shows title, subtitle and action', (tester) async {
      var acted = false;
      await pump(
        tester,
        LocketSectionHeader(
          title: 'Shortcuts',
          subtitle: 'Jump to a section',
          actionLabel: 'See all',
          onAction: () => acted = true,
        ),
      );
      expect(find.text('Shortcuts'), findsOneWidget);
      expect(find.text('Jump to a section'), findsOneWidget);
      await tester.tap(find.text('See all'));
      expect(acted, isTrue);
    });
  });

  group('empty states', () {
    testWidgets('empty state shows icon, title, message and actions',
        (tester) async {
      var acted = false;
      var secondary = false;
      await pump(
        tester,
        LocketEmptyState(
          icon: Icons.mail_outline,
          title: 'No email profiles yet.',
          message: 'Add your first profile to get started.',
          actionLabel: 'Add profile',
          onAction: () => acted = true,
          secondaryActionLabel: 'Learn more',
          onSecondaryAction: () => secondary = true,
        ),
      );
      expect(find.byIcon(Icons.mail_outline), findsOneWidget);
      expect(find.text('No email profiles yet.'), findsOneWidget);
      expect(
        find.text('Add your first profile to get started.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Add profile'));
      await tester.tap(find.text('Learn more'));
      expect(acted, isTrue);
      expect(secondary, isTrue);
    });
  });

  group('banners and snackbars', () {
    testWidgets('every severity renders its icon and message',
        (tester) async {
      await pump(
        tester,
        const Column(
          children: [
            LocketBanner(
              message: 'Info message',
              severity: LocketSeverity.info,
            ),
            LocketBanner(
              message: 'Done message',
              severity: LocketSeverity.success,
            ),
            LocketBanner(
              message: 'Careful message',
              severity: LocketSeverity.warning,
            ),
            LocketBanner(
              message: 'Problem message',
              severity: LocketSeverity.error,
            ),
          ],
        ),
      );
      expect(find.text('Info message'), findsOneWidget);
      expect(find.text('Done message'), findsOneWidget);
      expect(find.text('Careful message'), findsOneWidget);
      expect(find.text('Problem message'), findsOneWidget);
      expect(find.byIcon(Icons.info_outline), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber_outlined), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
    });

    testWidgets('banner action calls onAction', (tester) async {
      var acted = false;
      await pump(
        tester,
        LocketBanner(
          message: 'Permission needed',
          severity: LocketSeverity.warning,
          actionLabel: 'Grant',
          onAction: () => acted = true,
        ),
      );
      await tester.tap(find.text('Grant'));
      expect(acted, isTrue);
    });

    testWidgets('snackbar shows the message', (tester) async {
      await pump(
        tester,
        Builder(
          builder: (context) => LocketPrimaryButton(
            label: 'Copy',
            onPressed: () => showLocketSnackBar(context, 'Copied'),
          ),
        ),
      );
      await tester.tap(find.text('Copy'));
      await tester.pump();
      expect(find.text('Copied'), findsOneWidget);
    });
  });

  group('bottom sheets and delete confirm', () {
    // C-S03: the Design System's own sheet shell (showLocketSheet)
    // was removed — every production form uses EditBottomSheet via
    // showEditSheet, so the tests cover that canonical sheet.
    testWidgets('sheet opens with title and Save calls onSave',
        (tester) async {
      var saved = false;
      final formKey = GlobalKey<FormState>();
      await pump(
        tester,
        Builder(
          builder: (context) => LocketPrimaryButton(
            label: 'Open',
            onPressed: () => showEditSheet<void>(
              context: context,
              builder: (context) => EditBottomSheet(
                title: 'Add asset',
                formKey: formKey,
                fields: const [Text('Form goes here')],
                locale: 'en',
                onSave: () {
                  saved = true;
                  Navigator.of(context).pop();
                },
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Add asset'), findsOneWidget);
      expect(find.text('Form goes here'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(saved, isTrue);
    });

    testWidgets('delete confirm returns true on Delete, false on Cancel',
        (tester) async {
      bool? result;
      await pump(
        tester,
        Builder(
          builder: (context) => LocketPrimaryButton(
            label: 'Delete it',
            onPressed: () async {
              result = await showLocketDeleteConfirm(
                context: context,
                title: 'Delete profile',
                body: 'This cannot be undone.',
                itemName: 'meelad@example.com',
                deleteLabel: 'Delete',
                cancelLabel: 'Cancel',
              );
            },
          ),
        ),
      );
      await tester.tap(find.text('Delete it'));
      await tester.pumpAndSettle();
      expect(find.text('meelad@example.com'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(result, isTrue);

      result = null;
      await tester.tap(find.text('Delete it'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });
  });

  group('PIN keypad', () {
    testWidgets('digit keys report Latin digits, backspace reports',
        (tester) async {
      final pressed = <String>[];
      var backspaces = 0;
      await pump(
        tester,
        LocketPinKeypad(
          filledCount: 2,
          pinLength: 4,
          onDigit: pressed.add,
          onBackspace: () => backspaces++,
        ),
      );
      await tester.tap(find.text('1'));
      await tester.tap(find.text('5'));
      await tester.tap(find.byIcon(Icons.backspace_outlined));
      expect(pressed, ['1', '5']);
      expect(backspaces, 1);
    });

    testWidgets('Persian mode shows Persian digits on the keys',
        (tester) async {
      await pump(
        tester,
        LocketPinKeypad(
          filledCount: 0,
          pinLength: 4,
          locale: 'fa',
          onDigit: (_) {},
          onBackspace: () {},
        ),
      );
      expect(find.text('۳'), findsOneWidget);
      expect(find.text('۰'), findsOneWidget);
      expect(find.text('3'), findsNothing);
    });

    testWidgets('error text is shown', (tester) async {
      await pump(
        tester,
        LocketPinKeypad(
          filledCount: 0,
          pinLength: 4,
          errorText: 'Wrong PIN',
          onDigit: (_) {},
          onBackspace: () {},
        ),
      );
      expect(find.text('Wrong PIN'), findsOneWidget);
    });

    testWidgets('fingerprint key appears and reports when enabled',
        (tester) async {
      var fingerprinted = false;
      await pump(
        tester,
        LocketPinKeypad(
          filledCount: 0,
          pinLength: 4,
          showFingerprint: true,
          onFingerprint: () => fingerprinted = true,
          onDigit: (_) {},
          onBackspace: () {},
        ),
      );
      await tester.tap(find.byIcon(Icons.fingerprint));
      expect(fingerprinted, isTrue);
    });
  });

  group('countdown ring', () {
    testWidgets('ring shows the label and the progress', (tester) async {
      await pump(
        tester,
        const LocketCountdownRing(progress: 0.5, label: '15'),
      );
      expect(find.text('15'), findsOneWidget);
      final indicator = tester.widget<CircularProgressIndicator>(
        find.byType(CircularProgressIndicator),
      );
      expect(indicator.value, 0.5);
    });
  });
}
