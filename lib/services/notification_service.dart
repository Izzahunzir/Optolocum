import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AppNotification {
  const AppNotification({
    required this.id,
    required this.recipientId,
    required this.senderId,
    required this.type,
    required this.applicationId,
    required this.jobId,
    required this.text,
    required this.isRead,
    this.localOnly = false,
    this.createdAt,
    this.readAt,
  });

  final String id, recipientId, senderId, type, applicationId, jobId, text;
  final bool isRead;
  final bool localOnly;
  final Timestamp? createdAt, readAt;

  factory AppNotification.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data()!;
    return AppNotification(
      id: snapshot.id,
      recipientId: data['recipientId'] as String,
      senderId: data['senderId'] as String,
      type: data['type'] as String,
      applicationId: data['applicationId'] as String,
      jobId: data['jobId'] as String,
      text: data['text'] as String,
      isRead: data['isRead'] as bool,
      createdAt: data['createdAt'] as Timestamp?,
      readAt: data['readAt'] as Timestamp?,
    );
  }
}

/// A display-only group. Original notification documents remain unchanged.
class NotificationGroup {
  NotificationGroup(List<AppNotification> items)
      : items = List.unmodifiable(items);

  final List<AppNotification> items;
  String get id => items.first.id;
  String get recipientId => items.first.recipientId;
  bool get isRead => items.every((item) => item.isRead);
  Timestamp? get createdAt => items.last.createdAt;
  String get text {
    if (items.first.type == 'account_rejected') {
      return 'Your account was not approved. Tap to read the admin’s comment and resubmit your verification form.';
    }
    if (items.first.type == 'account_approved') {
      // Older approvals may have been stored before the confetti was added.
      return 'Your account has been approved 🎉🎉';
    }
    return items.length == 1
        ? items.first.text
        : 'You have received ${items.length} new messages.';
  }
}

/// Fixed 60-second window starting at the first message in each group.
/// A message arriving after a previous notification was read starts a new group.
List<NotificationGroup> groupNotifications(List<AppNotification> events) {
  int compareTime(Timestamp? a, Timestamp? b) {
    if (a == null) return b == null ? 0 : 1;
    if (b == null) return -1;
    return a.compareTo(b);
  }

  final ordered = [...events]..sort((a, b) {
    final order = compareTime(a.createdAt, b.createdAt);
    return order == 0 ? a.id.compareTo(b.id) : order;
  });
  final groups = <List<AppNotification>>[];
  final current = <String, List<AppNotification>>{};
  for (final item in ordered) {
    final time = item.createdAt;
    if (item.type != 'new_message' || time == null) {
      groups.add([item]);
      continue;
    }
    final key = '${item.recipientId}/${item.senderId}/${item.applicationId}';
    final previous = current[key];
    if (previous != null &&
        time.toDate().difference(previous.first.createdAt!.toDate()) <
            const Duration(seconds: 60) &&
        !previous.any((old) => old.isRead &&
            (old.readAt == null || time.compareTo(old.readAt!) >= 0))) {
      previous.add(item);
    } else {
      final next = <AppNotification>[item];
      groups.add(next);
      current[key] = next;
    }
  }
  return groups.map(NotificationGroup.new).toList()..sort((a, b) {
    final order = compareTime(a.createdAt, b.createdAt);
    // Keep unresolved server timestamps last, as in the original stream.
    if (a.createdAt == null || b.createdAt == null) {
      return order == 0 ? a.id.compareTo(b.id) : order;
    }
    return order == 0 ? a.id.compareTo(b.id) : -order;
  });
}

/// Show one actionable rejection while the signed-in profile is rejected.
/// A stored decision takes precedence over the local status reminder.
List<NotificationGroup> inboxNotifications(
  List<AppNotification> events, {
  required String? rejectedUid,
  required bool reminderRead,
}) {
  final groups = groupNotifications(events);
  NotificationGroup? rejection;
  groups.removeWhere((group) {
    if (group.items.first.type != 'account_rejected') return false;
    if (group.recipientId == rejectedUid) rejection ??= group;
    return true;
  });
  if (rejectedUid != null) {
    groups.insert(0, rejection ?? NotificationGroup([
      AppNotification(
        id: 'verification-reminder',
        recipientId: rejectedUid,
        senderId: 'system',
        type: 'account_rejected',
        applicationId: '',
        jobId: '',
        text: '',
        isRead: reminderRead,
        localOnly: true,
      ),
    ]));
  }
  return groups;
}

class NotificationService {
  NotificationService({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> get _notifications =>
      _firestore.collection('notifications');

  String _requireUid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw StateError('Please sign in to access notifications.');
    }
    return uid;
  }

  Future<String?> latestRejectionReason(String uid) async {
    if (_requireUid() != uid) throw StateError('Account changed.');
    // Check the latest decision, so an older rejection is never shown
    // in place of a more recent approval.
    final reviews = await _firestore
        .collection('verification_reviews')
        .doc(uid)
        .collection('revisions')
        .orderBy('reviewedAt', descending: true)
        .limit(1)
        .get(const GetOptions(source: Source.server));
    if (_requireUid() != uid) throw StateError('Account changed.');
    if (reviews.docs.isEmpty) return null;
    final review = reviews.docs.first.data();
    if (review['uid'] != uid || review['decision'] != 'rejected') return null;
    final reason = review['rejectionReason'];
    return reason is String && reason.trim().isNotEmpty ? reason.trim() : null;
  }

  void addApplicationNotification({
    required Transaction transaction,
    required String applicationId,
    required String jobId,
    required String recipientId,
    required String senderId,
    required String type,
  }) {
    final uid = _requireUid();

    if (uid != senderId || recipientId == senderId) {
      throw StateError('Invalid notification participants.');
    }

    final text = switch (type) {
      'new_application' =>
        'A locum has applied for your job posting.',
      'application_approved' =>
        'Your job application has been approved.',
      'application_rejected' =>
        'Your job application was not successful.',
      'job_completed' =>
        'Your locum job has been marked as completed.',
      _ => throw ArgumentError('Invalid notification type.'),
    };

    final notificationId = '${type}_$applicationId';

    transaction.set(_notifications.doc(notificationId), {
      'recipientId': recipientId,
      'senderId': senderId,
      'type': type,
      'applicationId': applicationId,
      'jobId': jobId,
      'text': text,
      'createdAt': FieldValue.serverTimestamp(),
      'isRead': false,
      'readAt': null,
    });
  }

    
  void addMessageNotification({
    required Transaction transaction,
    required String applicationId,
    required String jobId,
    required String messageId,
    required String recipientId,
    required String senderId,
  }) {
    final uid = _requireUid();

    if (uid != senderId || recipientId == senderId) {
      throw StateError('Invalid notification participants.');
    }

    final notificationId =
        'new_message_${applicationId}_$messageId';

    transaction.set(_notifications.doc(notificationId), {
      'recipientId': recipientId,
      'senderId': senderId,
      'type': 'new_message',
      'applicationId': applicationId,
      'jobId': jobId,
      'messageId': messageId,
      'text': 'You have received a new message.',
      'createdAt': FieldValue.serverTimestamp(),
      'isRead': false,
      'readAt': null,
    });
  }

  Stream<List<AppNotification>> watchMyNotifications() {
    final uid = _requireUid();
    return _notifications
        .where('recipientId', isEqualTo: uid)
        .snapshots()
        .map((snapshot) {
          if (_auth.currentUser?.uid != uid) return <AppNotification>[];
          final items = snapshot.docs.map(AppNotification.fromFirestore).toList();
          items.sort((a, b) {
            final first = a.createdAt;
            final second = b.createdAt;
            if (first == null && second == null) return a.id.compareTo(b.id);
            if (first == null) return 1;
            if (second == null) return -1;
            final order = second.compareTo(first);
            return order == 0 ? a.id.compareTo(b.id) : order;
          });
          return items;
        });
  }

  Future<void> markAsRead(String notificationId) async {
    final uid = _requireUid();
    if (notificationId.isEmpty || notificationId.contains('/')) {
      throw ArgumentError('Invalid notification ID.');
    }
    final ref = _notifications.doc(notificationId);
    await _firestore.runTransaction<void>((transaction) async {
      final snapshot = await transaction.get(ref);
      final data = snapshot.data();
      if (data == null || data['recipientId'] != uid ||
          _auth.currentUser?.uid != uid) {
        throw StateError('Notification unavailable.');
      }
      if (data['isRead'] == true) return;
      transaction.update(ref, {
        'isRead': true,
        'readAt': FieldValue.serverTimestamp(),
      });
    });
  }
}
