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
    this.createdAt,
    this.readAt,
  });

  final String id, recipientId, senderId, type, applicationId, jobId, text;
  final bool isRead;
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
