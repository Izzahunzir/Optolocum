import '../../services/job_expiry.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../services/job_service.dart';
import '../../services/messaging_services.dart';
import '../../services/notification_service.dart';
import '../../widgets/rejection_dialog.dart';
import 'L_profile_data.dart';

import 'L_account_verification.dart';
import 'L_verification_form.dart';
import 'L_jobDetails.dart';

class LocumNotification {
  const LocumNotification({
    required this.id,
    required this.text,
    this.isUnread = false,
  });
  final String id, text;
  final bool isUnread;
}

class LocumMessage {
  const LocumMessage({required this.text, this.isFromLocum = false});
  final String text;
  final bool isFromLocum;
}

class LocumConversation {
  const LocumConversation({
    required this.id,
    required this.name,
    required this.preview,
    this.jobId,
    this.isUnread = false,
    this.messages = const [],
  });
  final String id, name, preview;
  final String? jobId;
  final bool isUnread;
  final List<LocumMessage> messages;
}

/// Supply inbox data for the signed-in locum from the messaging service.
class LNotifications extends StatefulWidget {
  const LNotifications({
    super.key,
    this.notifications = const [],
    this.conversations = const [],
    this.onNotificationTap,
    this.onConversationRead,
    this.onSendMessage,
    this.initialConversation,
    this.onOpenJobStatus,
    this.onOpenHome,
  });
  final LocumConversation? initialConversation;
  final VoidCallback? onOpenJobStatus;
  final VoidCallback? onOpenHome;
  final List<LocumNotification> notifications;
  final List<LocumConversation> conversations;
  final ValueChanged<LocumNotification>? onNotificationTap;
  final ValueChanged<LocumConversation>? onConversationRead;
  final Future<void> Function(String conversationId, String text)?
  onSendMessage;

  @override
  State<LNotifications> createState() => _LNotificationsState();
}

class _LNotificationsState extends State<LNotifications> {
  static const _newJobType = 'new_job_posting';
  static const _storage = FlutterSecureStorage();
  static const _teal = Color(0xFF237F7D);
  final _input = TextEditingController();
  final _service = MessagingService();
  final _nameStreams =
      <String, Stream<DocumentSnapshot<Map<String, dynamic>>>>{};
  final _notificationService = NotificationService();
  final _markingNotifications = <String>{};
  Stream<List<AppNotification>>? _notificationStream;
  late final String? _uid;
  Stream<List<ChatConversation>>? _threads;
  Stream<List<ChatMessage>>? _messages;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _jobSubscription;
  final _jobPostings = <String, Map<String, dynamic>>{};
  final _readJobs = <String>{};
  Future<void> _saveReadJobs = Future.value();
  bool _jobReadStateLoaded = false;

  String get _readJobsKey =>
      'locum_read_job_postings:${FirebaseAuth.instance.app.options.projectId}:$_uid';

  bool get _sameAccount =>
      _uid != null && FirebaseAuth.instance.currentUser?.uid == _uid;

  bool _reminderRead = false;
  bool get _rejected => locumVerificationStatus.value == LocumVerificationStatus.rejected;

  void _verificationChanged() {
    setState(() {
      if (!_rejected) _reminderRead = false;
    });
  }

  @override
  void initState() {
    super.initState();
    locumVerificationStatus.addListener(_verificationChanged);
    final user = FirebaseAuth.instance.currentUser;
    _uid = user?.uid;
    if (_uid != null) {
      _notificationStream = _notificationService.watchMyNotifications();
      if (!_openedDirectly) {
        unawaited(_loadReadJobs());
        final joinedAt = user?.metadata.creationTime;
        _jobSubscription = JobService().getAvailableJobs().listen(
          (snapshot) {
            if (!mounted || !_sameAccount) return;
            setState(() {
              _jobPostings.clear();
              for (final doc in snapshot.docs) {
                final job = doc.data();
                final postedAt = job['createdAt'];
                if (!doc.metadata.hasPendingWrites &&
                    jobStatus(job) == 'available' &&
                    postedAt is Timestamp &&
                    (joinedAt == null ||
                        !postedAt.toDate().isBefore(joinedAt))) {
                  _jobPostings[doc.id] = job;
                }
              }
            });
          },
          onError: (Object error) {
            if (!mounted || !_sameAccount) return;
            setState(_jobPostings.clear);
            debugPrint('Unable to load new job postings: $error');
          },
        );
      }
    }

    if (_uid != null) {
      _threads = _service.watchMyConversations(isClinicOwner: false);

      final initial = widget.initialConversation;

      if (initial != null) {
        _conversation = initial;
        _messages = _service.watchMessages(initial.id);
      }
    }
  }

  bool get _openedDirectly => widget.initialConversation != null;

  void _closeChat() {
    if (_openedDirectly) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _conversation = null;
      _messages = null;
      _input.clear();
    });
  }

  void _openChat(LocumConversation thread) {
    if (!_sameAccount || _sending) {
      return;
    }
    setState(() {
      _conversation = thread;
      _messages = _service.watchMessages(thread.id);
      _input.clear();
    });
  }

  LocumConversation? _conversation;
  bool _sending = false;
  final _lastMarkedReadAt = <String, Timestamp>{};
  final _markingAsRead = <String>{};
  final _pendingReadAt = <String, Timestamp>{};

  @override
  void dispose() {
    unawaited(_jobSubscription?.cancel());
    locumVerificationStatus.removeListener(_verificationChanged);
    _input.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    final thread = _conversation;
    if (text.isEmpty || _sending || thread == null || !_sameAccount) {
      return;
    }
    setState(() => _sending = true);
    try {
      await _service.sendMessage(thread.id, text);
      if (mounted &&
          _conversation?.id == thread.id &&
          _input.text.trim() == text) {
        _input.clear();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Message could not be sent. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  bool _canMarkRead(String conversationId) =>
      mounted &&
      _sameAccount &&
      _conversation?.id == conversationId &&
      ModalRoute.of(context)?.isCurrent == true;

  Future<void> _markMessagesAsRead(
    String conversationId,
    List<ChatMessage> messages,
  ) async {
    if (!_canMarkRead(conversationId)) return;

    for (final message in messages) {
      final sentAt = message.sentAt;
      if (message.senderId == _uid || sentAt == null) continue;
      final pending = _pendingReadAt[conversationId];
      if (pending == null || sentAt.compareTo(pending) > 0) {
        _pendingReadAt[conversationId] = sentAt;
      }
    }

    if (!_markingAsRead.add(conversationId)) return;
    try {
      while (_canMarkRead(conversationId)) {
        final next = _pendingReadAt.remove(conversationId);
        if (next == null) break;
        final previous = _lastMarkedReadAt[conversationId];
        if (previous != null && next.compareTo(previous) <= 0) continue;
        await _service.markConversationAsRead(conversationId, next);
        _lastMarkedReadAt[conversationId] = next;
      }
    } catch (error) {
      debugPrint('Unable to update conversation read status: $error');
    } finally {
      _pendingReadAt.remove(conversationId);
      _markingAsRead.remove(conversationId);
    }
  }

  Future<void> _loadReadJobs() async {
    Set<String> savedJobIds = {};
    try {
      final saved = await _storage.read(key: _readJobsKey);
      if (saved != null) {
        final ids = jsonDecode(saved);
        if (ids is List) savedJobIds = ids.whereType<String>().toSet();
      }
    } catch (error) {
      debugPrint('Unable to restore read job notifications: $error');
    }
    if (!mounted || !_sameAccount) return;
    setState(() {
      _readJobs.addAll(savedJobIds);
      _jobReadStateLoaded = true;
    });
  }

  Iterable<AppNotification> get _jobNotifications sync* {
    if (!_sameAccount || !_jobReadStateLoaded) return;
    for (final entry in _jobPostings.entries) {
      final job = entry.value;
      final name = job['placeName'];
      yield AppNotification(
        id: '${_newJobType}_${entry.key}',
        recipientId: _uid!,
        senderId: job['clinicOwnerId']?.toString() ?? '',
        type: _newJobType,
        applicationId: '',
        jobId: entry.key,
        text: name is String && name.trim().isNotEmpty
            ? 'New job posting at ${name.trim()}.'
            : 'A new locum job has been posted.',
        isRead: _readJobs.contains(entry.key),
        createdAt: job['createdAt'] as Timestamp,
      );
    }
  }

  void _openJobPosting(String jobId) {
    final job = _jobPostings[jobId];
    if (job == null) return;
    if (!_readJobs.contains(jobId)) {
      setState(() => _readJobs.add(jobId));
      final key = _readJobsKey;
      final receipts = jsonEncode(_readJobs.toList());
      _saveReadJobs = _saveReadJobs.then((_) async {
        try {
          await _storage.write(key: key, value: receipts);
        } catch (error) {
          debugPrint('Unable to save read job notifications: $error');
        }
      });
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LJobDetails(jobId: jobId, job: job),
      ),
    );
  }

  Future<void> _readNotification(NotificationGroup item) async {
    if (_uid == null ||
        FirebaseAuth.instance.currentUser?.uid != _uid ||
        item.recipientId != _uid ||
        item.isRead ||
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

  Widget _row(String text, bool unread, VoidCallback onTap, {String? name}) =>
      Material(
        color: const Color(0xFFEBF5F3),
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 80),
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 20),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFD3DEDC))),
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
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                      ],
                      Text(
                        text,
                        maxLines: name == null ? null : 2,
                        overflow: name == null ? TextOverflow.visible : TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14),
                      ),
                    ],
                  ),
                ),
                if (unread) ...[
                  const SizedBox(width: 18),
                  Semantics(
                    label: 'Unread',
                    child: const Icon(
                      Icons.circle,
                      size: 11,
                      color: Colors.red,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );

  Widget _empty(String text) => Center(
    child: Text(text, style: const TextStyle(color: Colors.black54)),
  );

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: FirebaseAuth.instance.authStateChanges(),
    builder: (context, snapshot) {
      if (!_sameAccount) {
        return _empty('Please sign in again');
      }
      return _buildInbox(context);
    },
  );

  Widget _buildInbox(BuildContext context) {
    final selected = _conversation;
    if (selected != null) {
      final thread = selected;
      return PopScope(
        canPop: _openedDirectly,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && !_openedDirectly) {
            _closeChat();
          }
        },
        child: Column(
          children: [
            Container(
              color: _teal,
              padding: const EdgeInsets.only(bottom: 20),
              child: Column(
                children: [
                  SizedBox(
                    height: 72,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const Center(
                          child: Text(
                            'Messages',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: IconButton(
                            tooltip: _openedDirectly ? 'Back' : 'Back to inbox',
                            onPressed: _closeChat,
                            icon: const Icon(
                              Icons.arrow_back_ios_new_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    thread.name,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                  ),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<List<ChatMessage>>(
                key: ValueKey(thread.id),
                stream: _messages,
                builder: (context, snapshot) {
                  if (!_sameAccount) {
                    return _empty('Please sign in again');
                  }
                  if (snapshot.hasError) {
                    return _empty('Unable to load messages');
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) {
                      _markMessagesAsRead(thread.id, snapshot.data!);
                    }
                  });

                  final messages = snapshot.data!
                      .map(
                        (message) => LocumMessage(
                          text: message.text,
                          isFromLocum: message.senderId == _uid,
                        ),
                      )
                      .toList();
                  return messages.isEmpty
                      ? _empty('No messages yet')
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 28,
                            vertical: 30,
                          ),
                          itemCount: messages.length,
                          itemBuilder: (context, index) {
                            final message = messages[index];
                            return Align(
                              alignment: message.isFromLocum
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              child: Container(
                                constraints: BoxConstraints(
                                  maxWidth:
                                      MediaQuery.sizeOf(context).width * .76,
                                ),
                                margin: const EdgeInsets.only(bottom: 14),
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color: message.isFromLocum
                                      ? const Color(0xFFDDF0EC)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  message.text,
                                  style: const TextStyle(fontSize: 14),
                                ),
                              ),
                            );
                          },
                        );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 4,
                readOnly: _sending || !_sameAccount,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(
                  hintText: 'Type a message',
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(5),
                    borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(5),
                  ),
                  suffixIcon: !_sameAccount
                      ? null
                      : IconButton(
                          tooltip: 'Send message',
                          onPressed: _sending ? null : _send,
                          icon: Icon(
                            _sending
                                ? Icons.hourglass_empty
                                : Icons.send_outlined,
                            color: _teal,
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return StreamBuilder<List<AppNotification>>(
      stream: _notificationStream,
      builder: (context, notificationSnapshot) {
        return StreamBuilder<List<ChatConversation>>(
          stream: _threads,
          builder: (context, snapshot) {
            final threads = !_sameAccount
                ? <LocumConversation>[]
                : (snapshot.data ?? <ChatConversation>[])
                      .map(
                        (thread) => LocumConversation(
                          id: thread.id,
                          name: 'Clinic Owner',
                          jobId: thread.jobId,
                          preview: thread.lastMessage.isEmpty
                              ? 'Start a conversation'
                              : thread.lastMessage,
                          isUnread: thread.isUnreadFor(_uid!),
                        ),
                      )
                      .toList();
            final rawEvents = !_sameAccount || notificationSnapshot.hasError
                ? <AppNotification>[]
                : (notificationSnapshot.data ?? <AppNotification>[])
                      .where((item) => item.recipientId == _uid)
                      .toList();
            final events = inboxNotifications(
              [...rawEvents, ..._jobNotifications],
              rejectedUid: _sameAccount && _rejected ? _uid : null,
              reminderRead: _reminderRead,
            );
            return DefaultTabController(
              length: 2,
              child: Column(
                children: [
                  Container(
                    color: _teal,
                    child: Column(
                      children: [
                        const SizedBox(
                          height: 72,
                          child: Center(
                            child: Text(
                              'Inbox',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        TabBar(
                          labelColor: Colors.white,
                          unselectedLabelColor: Colors.white,
                          labelStyle: const TextStyle(fontSize: 13),
                          indicatorColor: const Color(0xFFFFB343),
                          indicatorSize: TabBarIndicatorSize.tab,
                          dividerColor: Colors.transparent,
                          tabs: [
                            Tab(
                              text:
                                  'Notifications (${events.where((item) => !item.isRead).length})',
                            ),
                            Tab(
                              text:
                                  'Messages (${threads.where((thread) => thread.isUnread).length})',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        !_sameAccount
                            ? _empty('Please sign in again')
                            : events.isEmpty && notificationSnapshot.hasError
                            ? _empty('Unable to load notifications')
                            : events.isEmpty && !notificationSnapshot.hasData
                            ? const Center(child: CircularProgressIndicator())
                            : events.isEmpty
                            ? _empty('No notifications yet')
                            : ListView.builder(
                                itemCount: events.length,
                                itemBuilder: (context, index) {
                                  final item = events[index];
                                  return _row(item.text, !item.isRead, () async {
                                    if (!_sameAccount ||
                                        item.recipientId != _uid) {
                                      return;
                                    }
                                    final event = item.items.first;
                                    if (event.type == _newJobType) {
                                      _openJobPosting(event.jobId);
                                      return;
                                    }
                                    final type = event.type;
                                    _readNotification(item);
                                    if (type == 'account_rejected' && _rejected) {
                                      final resubmit = await showRejectionDialog(
                                        context,
                                        uid: item.recipientId,
                                        service: _notificationService,
                                        accent: _teal,
                                      );
                                      if (!resubmit || !context.mounted || !_rejected) return;
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (formContext) => LVerificationForm(
                                            onSubmitted: () {
                                              Navigator.of(formContext).pop();
                                              if (mounted && _sameAccount) widget.onOpenHome?.call();
                                            },
                                          ),
                                        ),
                                      );
                                    } else if (type == 'account_approved') {
                                      Navigator.of(context).push(
                                        MaterialPageRoute<bool>(
                                          builder: (_) =>
                                              const LAccountVerification(),
                                        ),
                                      );
                                    } else if (type == 'new_message') {
                                      DefaultTabController.of(context)
                                          .animateTo(1);
                                    } else if (type == 'application_approved' ||
                                        type == 'application_expired' ||
                                        type == 'application_rejected') {
                                      widget.onOpenJobStatus?.call();
                                    }
                                  });
                                },
                              ),
                        !_sameAccount
                            ? _empty('Please sign in again')
                            : snapshot.hasError
                            ? _empty('Unable to load conversations')
                            : !snapshot.hasData
                            ? const Center(child: CircularProgressIndicator())
                            : threads.isEmpty
                            ? _empty('No messages yet')
                            : ListView(
                                children: threads
                                    .map(
                                      (thread) =>
                                          StreamBuilder<
                                            DocumentSnapshot<
                                              Map<String, dynamic>
                                            >
                                          >(
                                            key: ValueKey(thread.id),
                                            stream: thread.jobId == null
                                                ? null
                                                : _nameStreams.putIfAbsent(
                                                    thread.jobId!,
                                                    () => FirebaseFirestore
                                                        .instance
                                                        .collection(
                                                          'job_postings',
                                                        )
                                                        .doc(thread.jobId!)
                                                        .snapshots(),
                                                  ),
                                            builder: (context, nameSnapshot) {
                                              if (!_sameAccount) {
                                                return const SizedBox.shrink();
                                              }
                                              final value =
                                                  nameSnapshot.hasError
                                                  ? null
                                                  : nameSnapshot.data
                                                        ?.data()?['placeName'];
                                              final name =
                                                  value is String &&
                                                      value.trim().isNotEmpty
                                                  ? value.trim()
                                                  : thread.name;
                                              return _row(
                                                thread.preview,
                                                thread.isUnread,
                                                () => _openChat(
                                                  LocumConversation(
                                                    id: thread.id,
                                                    name: name,
                                                    preview: thread.preview,
                                                    jobId: thread.jobId,
                                                    isUnread: thread.isUnread,
                                                  ),
                                                ),
                                                name: name,
                                              );
                                            },
                                          ),
                                    )
                                    .toList(),
                              ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
