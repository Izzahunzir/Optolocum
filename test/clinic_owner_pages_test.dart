import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:mocktail/mocktail.dart';
import 'package:optolocum/features/auth/CO_signin.dart';
import 'package:optolocum/features/clinic_owner/CO_mainpage.dart';
import 'package:optolocum/features/clinic_owner/CO_verify_popup.dart';
import 'package:optolocum/features/clinic_owner/CO_verification_status.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:optolocum/features/clinic_owner/CO_verification_form.dart';
import 'package:optolocum/services/real_backend_workflows.dart';

class _Workflows extends Mock implements RealBackendWorkflows {}

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

class _Db extends Mock implements FirebaseFirestore {}

// ignore: subtype_of_sealed_class
class _Collection extends Mock
    implements CollectionReference<Map<String, dynamic>> {}

// ignore: subtype_of_sealed_class
class _Ref extends Mock implements DocumentReference<Map<String, dynamic>> {}

// ignore: subtype_of_sealed_class
class _Snapshot extends Mock
    implements DocumentSnapshot<Map<String, dynamic>> {}

class _Metadata extends Mock implements SnapshotMetadata {}

void main() {
  late _Workflows workflows;
  setUp(() {
    final previous = realBackendWorkflows;
    workflows = _Workflows();
    realBackendWorkflows = workflows;
    addTearDown(() => realBackendWorkflows = previous);
    final auth = _Auth();
    final user = _User();
    final db = _Db();
    final collection = _Collection();
    final ref = _Ref();
    final snapshot = _Snapshot();
    final metadata = _Metadata();
    when(() => workflows.auth).thenReturn(auth);
    when(() => workflows.firestore).thenReturn(db);
    when(() => auth.currentUser).thenReturn(user);
    when(() => user.uid).thenReturn('owner');
    when(() => db.collection('practice_owner_profiles')).thenReturn(collection);
    when(() => collection.doc('owner')).thenReturn(ref);
    when(() => ref.get(const GetOptions(source: Source.server)))
        .thenAnswer((_) async => snapshot);
    when(() => snapshot.exists).thenReturn(true);
    when(() => snapshot.metadata).thenReturn(metadata);
    when(() => metadata.hasPendingWrites).thenReturn(false);
    when(() => snapshot.data())
        .thenReturn({'verificationStatus': 'unverified'});
  });

  testWidgets('Empty jobs appears after approval, not while pending', (
    tester,
  ) async {
    coVerificationStatus.value = COVerificationStatus.unverified;
    addTearDown(
      () => coVerificationStatus.value = COVerificationStatus.unverified,
    );
    await tester.pumpWidget(
      MaterialApp(home: COMainPage(jobsStream: Stream.value([]))),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.description_rounded), findsNothing);
    coVerificationStatus.value = COVerificationStatus.pending;
    await tester.pump(const Duration(minutes: 5));
    expect(find.byIcon(Icons.description_rounded), findsNothing);
    expect(
      find.textContaining('Posting jobs and hiring require approval'),
      findsOneWidget,
    );
    expect(find.text('Profile'), findsOneWidget);
    coVerificationStatus.value = COVerificationStatus.approved;
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.description_rounded), findsOneWidget);
    expect(
      find.text(
        'Find qualified optometrists and staff by\ncreating your first job posting',
      ),
      findsOneWidget,
    );
  });
  for (final size in [const Size(320, 568), const Size(1440, 900)]) {
    testWidgets('Verified homepage adapts and ads scroll at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: COMainPage(isVerified: true, jobsStream: Stream.value([])),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('You haven’t posted any locum jobs yet'),
        findsOneWidget,
      );
      final ads = find.byKey(const Key('clinic-owner-ads'));
      final scrollable = find.descendant(
        of: ads,
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(scrollable).position;
      await tester.drag(ads, const Offset(-250, 0));
      await tester.pumpAndSettle();
      if (size.width < 700) expect(position.pixels, greaterThan(0));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Verification prompt overlays the unverified homepage', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var profileRequested = false;
    await tester.pumpWidget(
      MaterialApp(
        home: COVerifyPopup(
          displayName: 'Natalie Tan',
          jobsStream: Stream.value([]),
          onCompleteProfile: () => profileRequested = true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Hi, NATALIE TAN! 👋'), findsOneWidget);
    expect(find.text('You haven’t posted any locum jobs yet'), findsNothing);
    await tester.tap(find.text('Verify Now'));
    await tester.pumpAndSettle();
    expect(profileRequested, isTrue);
    expect(find.byType(Dialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Sign-in preview opens verification without granting verified access',
    (tester) async {
      when(
        () => workflows.signIn(
          accountType: 'practice_owner',
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async {});
      await tester.pumpWidget(
        MaterialApp(
          home: CompanyOwnerSigninPage(
            workflows: workflows,
            jobsStream: Stream.value([]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'natalie@gmail.com');
      await tester.enterText(fields.at(1), 'password123');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Login'));
      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();
      expect(find.text('Verify Now'), findsOneWidget);
      await tester.tap(find.text('Verify Now'));
      await tester.pumpAndSettle();
      expect(find.text('Account Verification'), findsOneWidget);
      expect(find.text('Company Information'), findsOneWidget);
      addTearDown(
        () => coVerificationStatus.value = COVerificationStatus.unverified,
      );
      coVerificationStatus.value = COVerificationStatus.pending;
      tester
          .widget<COVerificationForm>(find.byType(COVerificationForm))
          .onSubmitted!();
      await tester.pumpAndSettle();
      expect(find.byType(COVerificationForm), findsNothing);
      expect(find.byType(COMainPage), findsOneWidget);
      expect(find.textContaining('pending review'), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
