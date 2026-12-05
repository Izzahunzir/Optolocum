import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'notification_service.dart';

class ChatConversation {
  const ChatConversation({
    required this.id,
    required this.applicationId,
    required this.jobId,
    required this.clinicOwnerId,
    required this.locumId,
    required this.lastMessage,
    required this.lastSenderId,
    this.createdAt,
    this.lastMessageAt,
    this.clinicOwnerLastMessageAt,
    this.locumLastMessageAt,
    this.clinicOwnerLastReadAt,
    this.locumLastReadAt,
  });

  final String id;
  final String applicationId;
  final String jobId;
  final String clinicOwnerId;
  final String locumId;
  final String lastMessage;
  final String lastSenderId;

  final Timestamp? createdAt;
  final Timestamp? lastMessageAt;
  final Timestamp? clinicOwnerLastMessageAt;
  final Timestamp? locumLastMessageAt;
  final Timestamp? clinicOwnerLastReadAt;
  final Timestamp? locumLastReadAt;

  factory ChatConversation.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data()!;

    return ChatConversation(
      id: snapshot.id,
      applicationId: data['applicationId'] as String,
      jobId: data['jobId'] as String,
      clinicOwnerId: data['clinicOwnerId'] as String,
      locumId: data['locumId'] as String,
      lastMessage: data['lastMessage'] as String? ?? '',
      lastSenderId: data['lastSenderId'] as String? ?? '',
      createdAt: data['createdAt'] as Timestamp?,
      lastMessageAt: data['lastMessageAt'] as Timestamp?,
      clinicOwnerLastMessageAt: data['clinicOwnerLastMessageAt'] as Timestamp?,
      locumLastMessageAt: data['locumLastMessageAt'] as Timestamp?,
      clinicOwnerLastReadAt: data['clinicOwnerLastReadAt'] as Timestamp?,
      locumLastReadAt: data['locumLastReadAt'] as Timestamp?,
    );
  }

  bool hasParticipant(String uid) {
    return uid == clinicOwnerId || uid == locumId;
  }

  bool isUnreadFor(String uid) {
    if (!hasParticipant(uid)) {
      return false;
    }

    final isClinicOwner = uid == clinicOwnerId;
    final latestReceivedAt = isClinicOwner
        ? locumLastMessageAt
        : clinicOwnerLastMessageAt;
    final lastReadAt = isClinicOwner ? clinicOwnerLastReadAt : locumLastReadAt;

    if (latestReceivedAt == null) {
      return false;
    }

    return lastReadAt == null || latestReceivedAt.compareTo(lastReadAt) > 0;
  }
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.text,
    this.sentAt,
  });

  final String id;
  final String senderId;
  final String text;
  final Timestamp? sentAt;

  factory ChatMessage.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data()!;

    return ChatMessage(
      id: snapshot.id,
      senderId: data['senderId'] as String,
      text: data['text'] as String,
      sentAt: data['sentAt'] as Timestamp?,
    );
  }
}

class MessagingService {
  MessagingService({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> get _conversations =>
      _firestore.collection('conversations');

  String _requireUid() {
    final user = _auth.currentUser;

    if (user == null) {
      throw StateError('Please log in to access messaging.');
    }

    return user.uid;
  }

  Future<String> getOrCreateConversation(String applicationId) async {
    final uid = _requireUid();

    if (applicationId.isEmpty || applicationId.contains('/')) {
      throw ArgumentError('Invalid application ID.');
    }

    final applicationRef = _firestore
        .collection('applications')
        .doc(applicationId);

    final conversationRef = _conversations.doc(applicationId);

    return _firestore.runTransaction<String>((transaction) async {
      final applicationSnapshot = await transaction.get(applicationRef);

      if (!applicationSnapshot.exists) {
        throw StateError('Job application does not exist.');
      }

      final application = applicationSnapshot.data()!;

      final clinicOwnerId = application['clinicOwnerId'] as String;
      final locumId = application['locumId'] as String;
      final jobId = application['jobId'] as String;

      if (uid != clinicOwnerId && uid != locumId) {
        throw StateError('You cannot access this conversation.');
      }

      final conversationSnapshot = await transaction.get(conversationRef);

      if (_requireUid() != uid) {
        throw StateError('Your account has changed.');
      }

      if (conversationSnapshot.exists) {
        final existing = ChatConversation.fromFirestore(conversationSnapshot);

        if (existing.applicationId != applicationId ||
            existing.jobId != jobId ||
            existing.clinicOwnerId != clinicOwnerId ||
            existing.locumId != locumId) {
          throw StateError('Invalid conversation information.');
        }

        return conversationRef.id;
      }

      transaction.set(conversationRef, {
        'applicationId': applicationId,
        'jobId': jobId,
        'clinicOwnerId': clinicOwnerId,
        'locumId': locumId,
        'createdAt': FieldValue.serverTimestamp(),
        'lastMessage': '',
        'lastMessageAt': null,
        'lastSenderId': '',
        'clinicOwnerLastMessageAt': null,
        'locumLastMessageAt': null,
        'clinicOwnerLastReadAt': null,
        'locumLastReadAt': null,
      });

      return conversationRef.id;
    });
  }

  Stream<List<ChatConversation>> watchMyConversations({
    required bool isClinicOwner,
  }) {
    final uid = _requireUid();

    final participantField = isClinicOwner ? 'clinicOwnerId' : 'locumId';

    return _conversations
        .where(participantField, isEqualTo: uid)
        .snapshots()
        .map((snapshot) {
          final conversations = snapshot.docs
              .map(ChatConversation.fromFirestore)
              .toList();

          conversations.sort((a, b) {
            final aTime = a.lastMessageAt ?? a.createdAt;
            final bTime = b.lastMessageAt ?? b.createdAt;

            if (aTime == null && bTime == null) return 0;
            if (aTime == null) return 1;
            if (bTime == null) return -1;

            return bTime.compareTo(aTime);
          });

          return conversations;
        });
  }

  Future<void> sendMessage(String conversationId, String message) async {
    final uid = _requireUid();
    final text = message.trim();

    if (text.isEmpty) {
      throw ArgumentError('Message cannot be empty.');
    }

    if (text.length > 2000) {
      throw ArgumentError('Message cannot exceed 2000 characters.');
    }

    final conversationRef = _conversations.doc(conversationId);

    final messageRef = conversationRef.collection('messages').doc();

    await _firestore.runTransaction<void>((transaction) async {
      final snapshot = await transaction.get(conversationRef);

      if (!snapshot.exists) {
        throw StateError('Conversation does not exist.');
      }

      final conversation = ChatConversation.fromFirestore(snapshot);

      if (!conversation.hasParticipant(uid)) {
        throw StateError('You cannot send messages to this conversation.');
      }

      if (_requireUid() != uid) {
        throw StateError('Your account has changed.');
      }

      transaction.set(messageRef, {
        'senderId': uid,
        'text': text,
        'sentAt': FieldValue.serverTimestamp(),
      });

      final senderTimestampField = uid == conversation.clinicOwnerId
          ? 'clinicOwnerLastMessageAt'
          : 'locumLastMessageAt';

      transaction.update(conversationRef, {
        senderTimestampField: FieldValue.serverTimestamp(),
        'lastMessage': text,
        'lastMessageAt': FieldValue.serverTimestamp(),
        'lastSenderId': uid,
        'lastMessageId': messageRef.id,
      });


      NotificationService(
        firestore: _firestore,
        auth: _auth,
      ).addMessageNotification(
        transaction: transaction,
        applicationId: conversation.applicationId,
        jobId: conversation.jobId,
        messageId: messageRef.id,
        recipientId: uid == conversation.clinicOwnerId
            ? conversation.locumId
            : conversation.clinicOwnerId,
        senderId: uid,
      );
    });
  }

  Stream<List<ChatMessage>> watchMessages(String conversationId) {
    _requireUid();

    return _conversations
        .doc(conversationId)
        .collection('messages')
        .orderBy('sentAt', descending: false)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map(ChatMessage.fromFirestore).toList();
        });
  }

  Future<void> markConversationAsRead(
    String conversationId,
    Timestamp readThrough,
  ) async {
    final uid = _requireUid();

    final conversationRef = _conversations.doc(conversationId);

    await _firestore.runTransaction<void>((transaction) async {
      final snapshot = await transaction.get(conversationRef);

      if (!snapshot.exists) {
        throw StateError('Conversation does not exist.');
      }

      final conversation = ChatConversation.fromFirestore(snapshot);

      if (!conversation.hasParticipant(uid)) {
        throw StateError('You cannot access this conversation.');
      }

      if (_requireUid() != uid) {
        throw StateError('Your account has changed.');
      }

      final latestMessageAt = conversation.lastMessageAt;

      if (latestMessageAt == null ||
          readThrough.compareTo(latestMessageAt) > 0) {
        return;
      }

      final isClinicOwner = uid == conversation.clinicOwnerId;

      final previousReadAt = isClinicOwner
          ? conversation.clinicOwnerLastReadAt
          : conversation.locumLastReadAt;

      if (previousReadAt != null &&
          readThrough.compareTo(previousReadAt) <= 0) {
        return;
      }

      final readField = isClinicOwner
          ? 'clinicOwnerLastReadAt'
          : 'locumLastReadAt';

      transaction.update(conversationRef, {readField: readThrough});
    });
  }
}
