import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:optolocum/features/locum/L_profile.dart';
import 'package:optolocum/features/locum/L_profile_data.dart';
import 'package:optolocum/features/locum/L_verification_form.dart';
import 'package:optolocum/features/clinic_owner/CO_profile.dart';
import 'package:optolocum/services/locum_profile_service.dart';
import 'package:optolocum/services/practice_owner_profile_service.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

class _OwnerProfiles extends Mock implements PracticeOwnerProfileService {}

class _Profiles extends Mock implements LocumProfileService {}

void main() {
  setUpAll(
    () => registerFallbackValue(
      LocumProfileData(fields: const {}, documents: const []),
    ),
  );
  tearDown(() {
    locumProfileData.value = null;
    locumVerificationStatus.value = LocumVerificationStatus.unverified;
  });
  testWidgets('approved locum profile remains viewable and read-only', (
    tester,
  ) async {
    final profiles = _Profiles();
    final profile = LocumProfileData(
      uid: 'user',
      fields: {'Full Name': 'Sarah'},
      documents: const [],
      verificationStatus: 'approved',
    );
    when(() => profiles.currentUid).thenReturn('user');
    when(() => profiles.watchCompletedLocums('user'))
        .thenAnswer((_) => Stream.value(3));
    when(() => profiles.authStateChanges).thenAnswer((_) => Stream.value(null));
    when(() => profiles.load('user')).thenAnswer((_) async {
      locumProfileData.value = profile;
      locumVerificationStatus.value = LocumVerificationStatus.approved;
      return profile;
    });
    when(() => profiles.load('user', requireServer: true))
        .thenAnswer((_) async => profile);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LProfile(
            onLogout: () {},
            onContactUs: () {},
            onSavedJobs: () {},
            profileService: profiles,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sarah'), findsOneWidget);
    await tester.tap(find.text('Account Verification'));
    await tester.pumpAndSettle();
    expect(find.text('Account Verified'), findsOneWidget);
    expect(find.text('Full Name'), findsOneWidget);
    expect(find.text('Sarah'), findsOneWidget);
    expect(find.byType(LVerificationForm), findsNothing);
    expect(find.byType(TextField), findsNothing);
    verifyNever(() => profiles.save(any()));
  });
  testWidgets('owner profile shows details without edit controls', (
    tester,
  ) async {
    final auth = _Auth();
    final user = _User();
    final profiles = _OwnerProfiles();
    when(() => auth.currentUser).thenReturn(user);
    when(() => auth.authStateChanges()).thenAnswer((_) => Stream.value(user));
    when(() => user.uid).thenReturn('owner-1');
    when(() => profiles.watch('owner-1')).thenAnswer(
      (_) => Stream.value({
        'fullName': 'Ayla Habib',
        'clinicName': 'Vision Optics',
        'role': 'Manager',
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: COProfile(auth: auth, profileService: profiles),
      ),
    );
    await tester.pumpAndSettle();
    final name = find.text('Ayla Habib');
    final store = find.text('Vision Optics');
    expect(name, findsOneWidget);
    expect(store, findsOneWidget);
    expect(
      tester.getTopLeft(store).dy,
      greaterThan(tester.getTopLeft(name).dy),
    );
    expect(find.text('Clinic Owner'), findsNothing);
    expect(find.text('Manager'), findsNothing);
    expect(find.text('Clinic details not provided'), findsNothing);
    expect(find.text('Edit'), findsNothing);
    expect(find.byIcon(Icons.edit), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });
}
