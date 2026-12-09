import 'package:flutter_test/flutter_test.dart';
import 'package:locket/app_shell.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/more/notifications_settings_page.dart';
import 'package:locket/features/profile/profile_page.dart';
import 'package:locket/features/profile/user_profile.dart';
import 'package:locket/features/search/search_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'vault_mock.dart';

/// R-150: the shell header carries only the three global actions —
/// search, notifications, profile — on every tab, with no app icon
/// and no app name. The profile avatar opens the Profile page, where
/// saving a display name updates the header avatar.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    fakeVault.clear();
    installPersistingVaultMock();
    UserProfileStore.current.value = const UserProfile();
  });

  Future<void> pumpShell(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: AppShell(
          locale: 'en',
          onLocaleChanged: (_) {},
          themeMode: ThemeMode.system,
          onThemeModeChanged: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('header has the three actions and no app brand',
      (tester) async {
    await pumpShell(tester);
    expect(find.text('Locket'), findsNothing);
    expect(find.byTooltip('Search'), findsOneWidget);
    expect(
      find.byTooltip('Notifications & background'),
      findsOneWidget,
    );
    expect(find.byTooltip('Profile'), findsOneWidget);
    // No name set yet: the avatar is a person icon.
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(Icons.person),
      ),
      findsOneWidget,
    );
  });

  testWidgets('search action opens the search page', (tester) async {
    await pumpShell(tester);
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    expect(find.byType(SearchPage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(SearchPage), findsNothing);
  });

  testWidgets('notifications action opens the notifications view',
      (tester) async {
    await pumpShell(tester);
    await tester.tap(find.byTooltip('Notifications & background'));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsSettingsPage), findsOneWidget);
  });

  testWidgets('profile action opens the profile page', (tester) async {
    await pumpShell(tester);
    await tester.tap(find.byTooltip('Profile'));
    await tester.pumpAndSettle();
    expect(find.byType(ProfilePage), findsOneWidget);
  });

  testWidgets('saving a display name updates the header avatar',
      (tester) async {
    await pumpShell(tester);
    await tester.tap(find.byTooltip('Profile'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Meelad');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.byType(ProfilePage), findsNothing);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('M'),
      ),
      findsOneWidget,
    );
  });
}
