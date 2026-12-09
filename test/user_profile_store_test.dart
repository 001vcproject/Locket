import 'package:flutter_test/flutter_test.dart';
import 'package:locket/features/profile/user_profile.dart';

import 'memory_backend.dart';

/// R-150: the owner's basic info (display name, email, phone) is
/// stored locally as one JSON string under `user_profile`, through
/// the same JsonStore pattern as the saved locale and theme. It is
/// never synced: the sync engine only carries entity rows, and the
/// profile identifies the device's owner (D-162).
void main() {
  late MemoryBackend backend;

  setUp(() async {
    backend = MemoryBackend();
    // Reset the shared notifier: load from an empty backend so every
    // test starts from the empty default.
    await UserProfileStore.load(backend);
  });

  test('default profile is empty', () {
    const profile = UserProfile();
    expect(profile.displayName, isEmpty);
    expect(profile.email, isEmpty);
    expect(profile.phone, isEmpty);
    expect(profile.isEmpty, isTrue);
    expect(profile.initial, isEmpty);
  });

  test('initial is the first character of the display name', () {
    expect(const UserProfile(displayName: 'Meelad').initial, 'M');
    expect(const UserProfile(displayName: 'میلاد').initial, 'م');
  });

  test('save then load round-trips all three fields', () async {
    const profile = UserProfile(
      displayName: 'Meelad',
      email: 'meelad@example.com',
      phone: '+98 912 000 0000',
    );
    expect(await UserProfileStore.save(profile, backend), isTrue);
    final loaded = await UserProfileStore.load(backend);
    expect(loaded.displayName, 'Meelad');
    expect(loaded.email, 'meelad@example.com');
    expect(loaded.phone, '+98 912 000 0000');
    expect(loaded.isEmpty, isFalse);
  });

  test('load with nothing stored returns the empty default', () async {
    final loaded = await UserProfileStore.load(backend);
    expect(loaded, const UserProfile());
    expect(loaded.isEmpty, isTrue);
  });

  test('save trims surrounding whitespace', () async {
    const profile = UserProfile(
      displayName: '  Meelad  ',
      email: ' meelad@example.com ',
      phone: '  ',
    );
    expect(await UserProfileStore.save(profile, backend), isTrue);
    final loaded = await UserProfileStore.load(backend);
    expect(loaded.displayName, 'Meelad');
    expect(loaded.email, 'meelad@example.com');
    expect(loaded.phone, isEmpty);
  });

  test('corrupt stored JSON reads as the empty default, never throws',
      () async {
    backend.strings[UserProfileStore.storageKey] = '{not json';
    final loaded = await UserProfileStore.load(backend);
    expect(loaded, const UserProfile());
  });

  test('a stored non-object reads as the empty default', () async {
    backend.strings[UserProfileStore.storageKey] = '["a list"]';
    final loaded = await UserProfileStore.load(backend);
    expect(loaded, const UserProfile());
  });

  test('save updates the shared notifier on success', () async {
    const profile = UserProfile(displayName: 'Meelad');
    expect(UserProfileStore.current.value.displayName, isEmpty);
    await UserProfileStore.save(profile, backend);
    expect(UserProfileStore.current.value.displayName, 'Meelad');
  });

  test('failed save reports false and leaves the notifier unchanged',
      () async {
    backend.failAllSaves = true;
    expect(
      await UserProfileStore.save(
        const UserProfile(displayName: 'Meelad'),
        backend,
      ),
      isFalse,
    );
    expect(UserProfileStore.current.value.displayName, isEmpty);
    // The in-memory value is still loadable from the backend view.
    expect(await UserProfileStore.load(backend), const UserProfile());
  });

  test('fromJson defaults missing keys to empty strings', () {
    final profile = UserProfile.fromJson({'displayName': 'Meelad'});
    expect(profile.displayName, 'Meelad');
    expect(profile.email, isEmpty);
    expect(profile.phone, isEmpty);
    expect(
      profile.toJson(),
      {'displayName': 'Meelad', 'email': '', 'phone': ''},
    );
  });

  test('copyWith replaces only the given fields', () {
    const profile = UserProfile(displayName: 'Meelad', email: 'a@b.c');
    final next = profile.copyWith(phone: '123');
    expect(next.displayName, 'Meelad');
    expect(next.email, 'a@b.c');
    expect(next.phone, '123');
  });

  test('current notifier notifies listeners on save', () async {
    var notified = 0;
    void listener() => notified++;
    UserProfileStore.current.addListener(listener);
    addTearDown(() => UserProfileStore.current.removeListener(listener));
    await UserProfileStore.save(
      const UserProfile(displayName: 'Meelad'),
      backend,
    );
    expect(notified, 1);
  });
}
