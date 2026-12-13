// FlutterFire's platform interfaces provide test doubles for its singleton APIs.
// ignore_for_file: depend_on_referenced_packages

import 'dart:async';

import 'package:cloud_firestore_platform_interface/cloud_firestore_platform_interface.dart';
import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mocktail/mocktail.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:optolocum/features/clinic_owner/CO_account_verification.dart';
import 'package:optolocum/features/clinic_owner/CO_mainpage.dart';
import 'package:optolocum/features/clinic_owner/CO_notifications.dart';
import 'package:optolocum/features/locum/L_account_verification.dart';
import 'package:optolocum/features/locum/L_notifications.dart';
import 'package:optolocum/features/locum/L_jobDetails.dart';

import 'package:optolocum/features/clinic_owner/CO_verification_status.dart';
import 'package:optolocum/features/clinic_owner/CO_verification_form.dart';
import 'package:optolocum/features/locum/L_profile_data.dart';
import 'package:optolocum/features/locum/L_verification_form.dart';

const _reason =
    'The registration certificate has expired. Please upload a current copy.';
const _uid = 'recipient';
const _text = 'Your account has been approved 🎉🎉';
const _notificationPath = 'notifications/account_approved_revision';
final _metadata = SnapshotMetadataPlatform(false, false);
final _documentMetadata = InternalSnapshotMetadata(
  hasPendingWrites: false,
  isFromCache: false,
);

class _User extends Mock
    with MockPlatformInterfaceMixin
    implements UserPlatform {}

class _UserMetadata extends Mock implements UserMetadata {}

class _Auth extends FirebaseAuthPlatform {
  final user = _User();

  @override
  FirebaseAuthPlatform delegateFor({required FirebaseApp app}) => this;

  @override
  FirebaseAuthPlatform setInitialValues({
    InternalUserDetails? currentUser,
    String? languageCode,
  }) => this;

  @override
  UserPlatform get currentUser => user;

  @override
  Stream<UserPlatform?> authStateChanges() => Stream.value(user);
}

class _Firestore extends FirebaseFirestorePlatform {
  final notifications = StreamController<QuerySnapshotPlatform>.broadcast();
  final jobs = StreamController<QuerySnapshotPlatform>.broadcast();
  List<DocumentSnapshotPlatform> postedJobs = [];
  bool offline = false;
  String reason = _reason;
  Map<String, dynamic>? approval;

  void emitJob({String status = 'available', String name = 'Vision Optics'}) {
    postedJobs = [
      DocumentSnapshotPlatform(this, 'job_postings/earlier', {
        'placeName': 'Old Optics',
        'status': 'available',
        'createdAt': Timestamp(50, 0),
      }, _documentMetadata),
      DocumentSnapshotPlatform(this, 'job_postings/new-job', {
        'placeName': name,
        'clinicOwnerId': 'clinic-owner',
        'status': status,
        'createdAt': Timestamp(150, 0),
        'role': 'Optometrist',
      }, _documentMetadata),
    ];
    jobs.add(QuerySnapshotPlatform(postedJobs, [], _metadata));
  }

  @override
  FirebaseFirestorePlatform delegateFor({
    required FirebaseApp app,
    required String databaseId,
  }) => this;

  @override
  CollectionReferencePlatform collection(String collectionPath) =>
      _Collection(this, collectionPath);

  @override
  DocumentReferencePlatform doc(String documentPath) =>
      _Document(this, documentPath);

  @override
  Future<T?> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) async => await transactionHandler(_Transaction(this));

  void emitApproval({required String text}) {
    approval = {
      'recipientId': _uid,
      'senderId': 'system',
      'type': 'account_approved',
      'applicationId': '',
      'jobId': '',
      'text': text,
      'createdAt': Timestamp(100, 0),
      'isRead': false,
      'readAt': null,
    };
    emitNotifications();
  }

  void emitNotifications() {
    notifications.add(
      QuerySnapshotPlatform(
        [
          DocumentSnapshotPlatform(
            this,
            _notificationPath,
            approval,
            _documentMetadata,
          ),
        ],
        [],
        _metadata,
      ),
    );
  }
}

class _Document extends DocumentReferencePlatform {
  _Document(super.firestore, super.path);

  @override
  Future<DocumentSnapshotPlatform> get([GetOptions? options]) async =>
      DocumentSnapshotPlatform(firestore, path, {
        'verificationStatus': 'rejected',
      }, _documentMetadata);
}

class _Collection extends CollectionReferencePlatform {
  _Collection(this.db, String path) : super(db, path);

  final _Firestore db;

  @override
  Map<String, dynamic> get parameters => {
    'where': <List<dynamic>>[],
    'orderBy': <List<dynamic>>[],
  };

  @override
  QueryPlatform orderBy(Iterable<List<dynamic>> orders) {
    expect(path, 'verification_reviews/$_uid/revisions');
    expect(orders.first.last, true);
    return this;
  }

  @override
  QueryPlatform limit(int limit) {
    expect(limit, 1);
    return this;
  }

  @override
  Future<QuerySnapshotPlatform> get([
    GetOptions options = const GetOptions(),
  ]) async {
    expect(path, 'verification_reviews/$_uid/revisions');
    if (db.offline) throw StateError('Offline');
    return QuerySnapshotPlatform(
      [
        DocumentSnapshotPlatform(db, '$path/latest', {
          'uid': _uid,
          'decision': 'rejected',
          'rejectionReason': db.reason,
          'reviewedAt': Timestamp(105, 0),
        }, _documentMetadata),
      ],
      [],
      _metadata,
    );
  }

  @override
  QueryPlatform where(List<List<dynamic>> conditions) {
    if (path == 'notifications') {
      expect(conditions, [
        [
          FieldPath(const ['recipientId']),
          '==',
          _uid,
        ],
      ]);
    }
    if (path == 'job_postings') {
      expect(conditions, [
        [
          FieldPath(const ['status']),
          '==',
          'available',
        ],
      ]);
    }
    return this;
  }

  @override
  Stream<QuerySnapshotPlatform> snapshots({
    bool includeMetadataChanges = false,
    required ListenSource listenSource,
  }) async* {
    yield QuerySnapshotPlatform([], [], _metadata);
    if (path == 'notifications') yield* db.notifications.stream;
    if (path == 'job_postings') {
      yield QuerySnapshotPlatform(db.postedJobs, [], _metadata);
      yield* db.jobs.stream;
    }
  }

  @override
  DocumentReferencePlatform doc([String? path]) => db.doc('${this.path}/$path');
}

class _Transaction extends TransactionPlatform {
  _Transaction(this.db);

  final _Firestore db;

  @override
  Future<DocumentSnapshotPlatform> get(String documentPath) async {
    expect(documentPath, _notificationPath);
    return DocumentSnapshotPlatform(
      db,
      documentPath,
      db.approval,
      _documentMetadata,
    );
  }

  @override
  TransactionPlatform update(
    String documentPath,
    Map<FieldPath, dynamic> data,
  ) {
    expect(documentPath, _notificationPath);
    expect(
      data.keys,
      unorderedEquals([
        FieldPath(const ['isRead']),
        FieldPath(const ['readAt']),
      ]),
    );
    db.approval!['isRead'] = data[FieldPath(const ['isRead'])];
    db.approval!['readAt'] = Timestamp(101, 0);
    db.emitNotifications();
    return this;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final db = _Firestore();
  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    final auth = _Auth();
    when(() => auth.user.uid).thenReturn(_uid);
    final metadata = _UserMetadata();
    when(() => metadata.creationTime)
        .thenReturn(DateTime.fromMillisecondsSinceEpoch(100000, isUtc: true));
    when(() => auth.user.metadata).thenReturn(metadata);
    FirebaseAuthPlatform.instance = auth;
    FirebaseFirestorePlatform.instance = db;
  });

  setUp(() {
    db.reason = _reason;
    db.offline = false;
    db.approval = null;
    db.postedJobs = [];
    FlutterSecureStorage.setMockInitialValues({});
  });
  tearDownAll(() async {
    await db.notifications.close();
    await db.jobs.close();
  });

  testWidgets('Notifications navigation opens an empty inbox', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: COMainPage(jobsStream: Stream.value([]))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Notifications (0)'), findsOneWidget);
    expect(find.text('No notifications yet'), findsOneWidget);
    await tester.tap(find.text('Messages (0)'));
    await tester.pumpAndSettle();
    expect(find.text('No messages yet'), findsOneWidget);
  });

  testWidgets('new job postings open details and retain their read state', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LNotifications()));
    await tester.pumpAndSettle();
    expect(find.text('No notifications yet'), findsOneWidget);

    db.emitJob();
    await tester.pumpAndSettle();
    expect(find.text('Notifications (1)'), findsOneWidget);
    expect(find.textContaining('Old Optics'), findsNothing);
    await tester.tap(find.text('New job posting at Vision Optics.'));
    await tester.pumpAndSettle();
    final details = tester.widget<LJobDetails>(find.byType(LJobDetails));
    expect(details.jobId, 'new-job');
    expect(details.job['placeName'], 'Vision Optics');

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Notifications (0)'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const MaterialApp(home: LNotifications()));
    await tester.pumpAndSettle();
    expect(find.text('New job posting at Vision Optics.'), findsOneWidget);
    expect(find.text('Notifications (0)'), findsOneWidget);

    db.emitJob(name: 'Vision Optics Central');
    await tester.pumpAndSettle();
    expect(
      find.text('New job posting at Vision Optics Central.'),
      findsOneWidget,
    );
    expect(find.text('Notifications (0)'), findsOneWidget);

    db.emitJob(status: 'deleted');
    await tester.pumpAndSettle();
    expect(find.text('No notifications yet'), findsOneWidget);
  });

  testWidgets('Narrow inbox wraps rejection and retries a long review', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(
      () => coVerificationStatus.value = COVerificationStatus.unverified,
    );
    coVerificationStatus.value = COVerificationStatus.rejected;
    db.offline = true;
    db.reason = List.filled(12, _reason).join(' ');
    await tester.pumpWidget(const MaterialApp(home: CONotifications()));
    await tester.pumpAndSettle();
    final notice = find.textContaining('Your account was not approved');
    expect(tester.getSize(notice).height, greaterThan(50));
    await tester.tap(notice);
    await tester.pumpAndSettle();
    db.offline = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text(db.reason), findsOneWidget);
    expect(tester.getSize(find.text(db.reason)).height, greaterThan(568));
    await tester.tap(find.text('Resubmit Verification'));
    await tester.pumpAndSettle();
    expect(find.byType(COVerificationForm), findsOneWidget);
  });

  for (final (inbox, form) in const [
    (CONotifications(), COVerificationForm),
    (LNotifications(), LVerificationForm),
  ]) {
    testWidgets('${inbox.runtimeType} shows one rejection and opens the form', (
      tester,
    ) async {
      addTearDown(() {
        coVerificationStatus.value = COVerificationStatus.unverified;
        locumVerificationStatus.value = LocumVerificationStatus.unverified;
      });
      await tester.pumpWidget(MaterialApp(home: inbox));
      await tester.pumpAndSettle();
      final notice = find.textContaining('Your account was not approved');
      expect(notice, findsNothing);
      coVerificationStatus.value = COVerificationStatus.rejected;
      locumVerificationStatus.value = LocumVerificationStatus.rejected;
      await tester.pumpAndSettle();
      expect(notice, findsOneWidget);
      expect(find.text('Notifications (1)'), findsOneWidget);
      final label = tester.widget<Text>(notice);
      expect(label.maxLines, isNull);
      expect(label.overflow, TextOverflow.visible);
      await tester.tap(notice);
      await tester.pumpAndSettle();
      expect(find.byType(form), findsNothing);
      expect(find.text(_reason), findsOneWidget);
      await tester.tap(find.text('Resubmit Verification'));
      await tester.pumpAndSettle();
      expect(find.byType(form), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Notifications (0)'), findsOneWidget);
      db.emitApproval(text: 'Decision');
      db.approval!['type'] = 'account_rejected';
      db.emitNotifications();
      await tester.pumpAndSettle();
      expect(notice, findsOneWidget);
      await tester.tap(notice);
      await tester.pumpAndSettle();
      expect(find.text(_reason), findsOneWidget);
      await tester.tap(find.text('Resubmit Verification'));
      await tester.pumpAndSettle();
      expect(find.byType(form), findsOneWidget);
      expect(db.approval!['isRead'], isTrue);
      await tester.pageBack();
      coVerificationStatus.value = COVerificationStatus.pending;
      locumVerificationStatus.value = LocumVerificationStatus.pending;
      await tester.pumpAndSettle();
      expect(notice, findsNothing);
    });
  }

  testWidgets('locum expiry notice opens job status and marks as read', (tester) async {
    var opened = false;
    await tester.pumpWidget(MaterialApp(
      home: LNotifications(onOpenJobStatus: () => opened = true),
    ));
    await tester.pumpAndSettle();
    const message = 'Your application for Optometrist at Vision Care has expired '
        'because the shift started before a hiring decision was made.';
    db.emitApproval(text: message);
    db.approval!['type'] = 'application_expired';
    db.emitNotifications();
    await tester.pumpAndSettle();
    await tester.tap(find.text(message));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
    expect(db.approval!['isRead'], isTrue);
  });

  testWidgets('owner can read a shift expiry notice', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: CONotifications()));
    await tester.pumpAndSettle();
    const message = 'Your job posting for Optometrist at Vision Care has expired '
        'because the shift has started. It’s no longer accepting applications.';
    db.emitApproval(text: message);
    db.approval!['type'] = 'job_expired';
    db.emitNotifications();
    await tester.pumpAndSettle();
    expect(find.text('Notifications (1)'), findsOneWidget);
    await tester.tap(find.text(message));
    await tester.pumpAndSettle();
    expect(db.approval!['isRead'], isTrue);
    expect(find.text('Notifications (0)'), findsOneWidget);
  });

  for (final (inbox, page) in const [
    (CONotifications(), COAccountVerification),
    (LNotifications(), LAccountVerification),
  ]) {
    testWidgets(
      '${inbox.runtimeType} streams approval and opens verification',
      (tester) async {
        await tester.pumpWidget(MaterialApp(home: inbox));
        await tester.pumpAndSettle();
        expect(find.text(_text), findsNothing);

        db.emitApproval(text: 'Your account has been approved.');
        await tester.pumpAndSettle();
        expect(find.text('Notifications (1)'), findsOneWidget);
        await tester.tap(find.text(_text));
        await tester.pumpAndSettle();
        expect(find.byType(page), findsOneWidget);
        expect(db.approval!['isRead'], isTrue);
        expect(db.approval!['readAt'], isA<Timestamp>());

        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text(_text), findsOneWidget);
        expect(find.text('Notifications (0)'), findsOneWidget);

        db.emitApproval(text: _text);
        await tester.pumpAndSettle();
        expect(find.text(_text), findsOneWidget);
      },
    );
  }
}
