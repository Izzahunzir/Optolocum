import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:optolocum/features/locum/L_account_verification.dart';
import 'package:optolocum/features/locum/L_profile.dart';
import 'package:optolocum/features/locum/L_profile_data.dart';
import 'package:optolocum/features/locum/L_verification_form.dart';
import 'package:optolocum/services/locum_profile_service.dart';

class _Profiles extends Mock implements LocumProfileService {}

void main() {
  testWidgets('profile verification page follows live status and opens form', (
    tester,
  ) async {
    final service = _Profiles();
    final profile = LocumProfileData(
      uid: 'user',
      fields: {'Full Name': 'Sarah'},
      documents: [],
    );
    when(() => service.currentUid).thenReturn('user');
    when(() => service.watchCompletedLocums('user'))
        .thenAnswer((_) => Stream.value(3));
    when(() => service.authStateChanges).thenAnswer((_) => Stream.value(null));
    when(() => service.load('user')).thenAnswer((_) async {
      locumProfileData.value = profile;
      return profile;
    });
    when(() => service.load('user', requireServer: true)).thenAnswer(
      (_) async => LocumProfileData(
        uid: 'user',
        fields: {'Full Name': 'Sarah', 'NRIC': '000000002912'},
        documents: [],
        verificationStatus: 'approved',
      ),
    );
    locumVerificationStatus.value = LocumVerificationStatus.unverified;
    addTearDown(() {
      locumVerificationStatus.value = LocumVerificationStatus.unverified;
      locumProfileData.value = null;
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LProfile(
            onLogout: () {},
            onContactUs: () {},
            onSavedJobs: () {},
            profileService: service,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Account Verification'));
    await tester.pumpAndSettle();
    expect(find.byType(LAccountVerification), findsOneWidget);
    expect(find.text('Not Verified'), findsOneWidget);
    locumVerificationStatus.value = LocumVerificationStatus.pending;
    await tester.pumpAndSettle();
    expect(find.text('Pending Verification'), findsOneWidget);
    expect(find.text('Complete Your Profile'), findsNothing);
    locumVerificationStatus.value = LocumVerificationStatus.approved;
    await tester.pumpAndSettle();
    expect(find.text('Account Verified'), findsOneWidget);
    expect(find.text('Personal Information'), findsOneWidget);
    expect(find.text('••••••••2912'), findsOneWidget);
    expect(find.text('000000002912'), findsNothing);
    expect(find.text('Complete Your Profile'), findsNothing);
    locumVerificationStatus.value = LocumVerificationStatus.rejected;
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resubmit Verification'));
    await tester.pumpAndSettle();
    expect(find.byType(LVerificationForm), findsOneWidget);
  });
}
