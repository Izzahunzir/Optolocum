import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../services/messaging_services.dart';
import '../../services/notification_service.dart';
import '../../widgets/rejection_dialog.dart';
import 'CO_verification_status.dart';
import '../../services/application_service.dart';

import 'CO_account_verification.dart';
import 'CO_navigation.dart';
import 'CO_mainpage.dart';
import 'CO_profile.dart';
import 'CO_messages.dart';
import 'CO_locum_activity.dart';

class CONotification {
  const CONotification({
    required this.id,
    required this.clinicOwnerId,
    required this.jobId,
    required this.text,
    this.isUnread = false,
  });
  final String id, clinicOwnerId, jobId, text;
  final bool isUnread;
}

class COConversation {
  const COConversation({
    required this.id,
    required this.clinicOwnerId,
    required this.applicantName,
    required this.preview,
    this.jobId,
    this.locumId,
    this.isUnread = false,
    this.messages = const [],
  });
  final String id, clinicOwnerId, applicantName, preview;
  final String? jobId, locumId;
  final bool isUnread;
  final List<COChatMessage> messages;
}

/// Inject account-scoped events and conversations from the future inbox service.
class CONotifications extends StatefulWidget {
  const CONotifications({
    super.key,
    this.clinicOwnerId,
    this.notifications = const [],
    this.conversations = const [],
    this.onNotificationTap,
    this.onConversationRead,
    this.onSendMessage,
  });
  final String? clinicOwnerId;
  final List<CONotification> notifications;
  final List<COConversation> conversations;
  final ValueChanged<CONotification>? onNotificationTap;
  final ValueChanged<COConversation>? onConversationRead;
  final Future<void> Function(String conversationId, String message)?
  onSendMessage;

  @override
  State<CONotifications> createState() => _CONotificationsState();
}

class _CONotificationsState extends State<CONotifications> {
  final _nameStreams = <String, Stream<ApplicantSummary>>{};
  final _notificationService = NotificationService();
  final _markingNotifications = <String>{};
  Stream<List<AppNotification>>? _notificationStream;
  late final String? _uid;
  late final Stream<List<ChatConversation>>? _stream;

  bool _reminderRead = false;
  bool get _rejected => coVerificationStatus.value == COVerificationStatus.rejected;

  void _verificationChanged() {
    setState(() {
      if (!_rejected) _reminderRead = false;
    });
  }

  @override
  void initState() {
    super.initState();
    coVerificationStatus.addListener(_verificationChanged);
    _uid = FirebaseAuth.instance.currentUser?.uid;
    if (_uid != null) {
      _notificationStream = _notificationService.watchMyNotifications();
    }
    _stream = _uid == null
        ? null
        : MessagingService().watchMyConversations(isClinicOwner: true);
  }

  @override
  void dispose() {
    coVerificationStatus.removeListener(_verificationChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        return StreamBuilder<List<AppNotification>>(
          stream: _notificationStream,
          builder: (context, notificationSnapshot) {
            return StreamBuilder<List<ChatConversation>>(
              stream: _stream,
              builder: (context, snapshot) {
                final uid = _uid;
                final active =
                    uid != null && FirebaseAuth.instance.currentUser?.uid == uid;
                final threads = uid == null || !active
                    ? <COConversation>[]
                    : (snapshot.data ?? <ChatConversation>[])
                          .where((chat) => chat.clinicOwnerId == uid)
                          .map(
                            (chat) => COConversation(
                              id: chat.id,
                              clinicOwnerId: chat.clinicOwnerId,
                              applicantName: 'Locum Applicant',
                              jobId: chat.jobId,
                              locumId: chat.locumId,
                              preview: chat.lastMessage.isEmpty
                                  ? 'Start a conversation'
                                  : chat.lastMessage,
                              isUnread: chat.isUnreadFor(uid),
                            ),
                          )
                          .toList();
                return _buildInbox(
                  context,
                  threads,
                  !active
                      ? 'Please log in to access messaging.'
                      : snapshot.hasError
                      ? 'Could not load conversations.'
                      : null,
                  active && !snapshot.hasError && !snapshot.hasData,
                  notificationSnapshot,
                );
              },
            );
          },
        );
      },
    );
  }

  Future<void> _readNotification(NotificationGroup item) async {
    if (_uid == null || FirebaseAuth.instance.currentUser?.uid != _uid ||
        item.recipientId != _uid || item.isRead ||
        !_markingNotifications.add(item.id)) {
      return;
    }
    try {
      if (item.items.first.localOnly) {
        setState(() => _reminderRead = true);
        return;
      }
      for (final member in item.items) {
        if (FirebaseAuth.instance.currentUser?.uid != _uid) return;
        if (!member.isRead) {
          await _notificationService.markAsRead(member.id);
        }
      }
    } catch (_) {
      if (mounted && FirebaseAuth.instance.currentUser?.uid == _uid) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to mark notification as read.')),
        );
      }
    } finally {
      _markingNotifications.remove(item.id);
    }
  }

  Widget _buildInbox(
    BuildContext context,
    List<COConversation> threads,
    String? messageError,
    bool loading,
    AsyncSnapshot<List<AppNotification>> notificationSnapshot,
  ) {
    final active = _uid != null && FirebaseAuth.instance.currentUser?.uid == _uid;
    final rawEvents = !active || notificationSnapshot.hasError
        ? <AppNotification>[]
        : (notificationSnapshot.data ?? <AppNotification>[])
            .where((item) => item.recipientId == _uid)
            .toList();
    final events = inboxNotifications(
      rawEvents,
      rejectedUid: active && _rejected ? _uid : null,
      reminderRead: _reminderRead,
    );
    Widget empty(String text) => Center(
      child: Text(text, style: const TextStyle(color: Colors.grey)),
    );
    Widget row(String text, bool unread, VoidCallback? onTap, {String? name}) =>
        Material(
          color: const Color(0xFFDDF0FF),
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 88),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFFCDD6DD))),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (name != null) ...[
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                        ],
                        Text(
                          text,
                          maxLines: name == null ? null : 2,
                          overflow: name == null ? TextOverflow.visible : TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  if (unread)
                    Semantics(
                      label: 'Unread',
                      child: const Icon(
                        Icons.circle,
                        color: Colors.red,
                        size: 12,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: const Color(0xFFF2FAFE),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          centerTitle: true,
          backgroundColor: const Color(0xFF3B4E92),
          foregroundColor: Colors.white,
          title: const Text(
            'Inbox',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          bottom: TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white,
            indicatorColor: const Color(0xFFFFAD45),
            indicatorSize: TabBarIndicatorSize.tab,
            dividerColor: Colors.transparent,
            tabs: [
              Tab(text: 'Notifications (${events.where((item) => !item.isRead).length})'),
              Tab(text: 'Messages (${threads.where((thread) => thread.isUnread).length})'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            !active
                ? empty('Please sign in again')
                : events.isEmpty && notificationSnapshot.hasError
                ? empty('Unable to load notifications')
                : events.isEmpty && !notificationSnapshot.hasData
                ? const Center(child: CircularProgressIndicator())
                : events.isEmpty
                ? empty('No notifications yet')
                : ListView.builder(
                    itemCount: events.length,
                    itemBuilder: (context, index) {
                      final item = events[index];
                      return row(item.text, !item.isRead, () async {
                        if (FirebaseAuth.instance.currentUser?.uid != _uid ||
                            item.recipientId != _uid) {
                          return;
                        }
                        final type = item.items.first.type;
                        _readNotification(item);
                        if (type == 'account_rejected' && _rejected) {
                          final resubmit = await showRejectionDialog(
                            context,
                            uid: item.recipientId,
                            service: _notificationService,
                            accent: const Color(0xFF3B4E92),
                          );
                          if (!resubmit || !context.mounted || !_rejected) return;
                          COAccountVerification.openForm(context);
                        } else if (type == 'account_approved') {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const COAccountVerification(),
                            ),
                          );
                        } else if (type == 'new_message') {
                          DefaultTabController.of(context).animateTo(1);
                        } else if (type == 'new_application') {
                          Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => const COLocumActivity(),
                            ),
                          );
                        }
                      });
                    },
                  ),
            messageError != null
                ? empty(messageError)
                : loading
                ? const Center(child: CircularProgressIndicator())
                : threads.isEmpty
                ? empty('No messages yet')
                : ListView(
                    children: threads
                        .map(
                          (thread) => StreamBuilder<ApplicantSummary>(
                            key: ValueKey(thread.id),
                            stream: _nameStreams.putIfAbsent(
                              thread.id,
                              () => ApplicationService().watchApplicantSummary(
                                applicationId: thread.id,
                                locumId: thread.locumId ?? '',
                              ),
                            ),
                            builder: (context, nameSnapshot) {
                              if (_uid == null ||
                                  FirebaseAuth.instance.currentUser?.uid !=
                                      _uid) {
                                return const SizedBox.shrink();
                              }
                              final name = nameSnapshot.hasError
                                  ? thread.applicantName
                                  : nameSnapshot.data?.displayName ??
                                        thread.applicantName;
                              return row(thread.preview, thread.isUnread, () {
                                if (FirebaseAuth.instance.currentUser?.uid !=
                                    _uid) {
                                  return;
                                }
                                Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) => COMessages(
                                      conversation: COConversation(
                                        id: thread.id,
                                        clinicOwnerId: thread.clinicOwnerId,
                                        applicantName: name,
                                        preview: thread.preview,
                                        jobId: thread.jobId,
                                        locumId: thread.locumId,
                                        isUnread: thread.isUnread,
                                      ),
                                      liveMessaging: true,
                                    ),
                                  ),
                                );
                              }, name: name);
                            },
                          ),
                        )
                        .toList(),
                  ),
          ],
        ),
        bottomNavigationBar: CONavigation(
          notificationsSelected: true,
          onNotifications: () {},
          onHome: () => Navigator.pushAndRemoveUntil(
            context,
            COMainPage.route(),
            (route) => route.isFirst,
          ),
          onProfile: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const COProfile()),
          ),
        ),
      ),
    );
  }
}
