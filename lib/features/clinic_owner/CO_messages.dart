import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../services/messaging_services.dart';

import 'CO_notifications.dart';
import 'CO_navigation.dart';
import 'CO_mainpage.dart';
import 'CO_profile.dart';

class COChatMessage {
  const COChatMessage({
    required this.id,
    required this.text,
    this.isFromClinic = false,
  });
  final String id, text;
  final bool isFromClinic;
}

class COMessages extends StatefulWidget {
  const COMessages({
    super.key,
    required this.conversation,
    this.onSendMessage,
    this.liveMessaging = false,
  });
  final bool liveMessaging;
  final COConversation conversation;
  final Future<void> Function(String conversationId, String message)?
  onSendMessage;

  @override
  State<COMessages> createState() => _COMessagesState();
}

class _COMessagesState extends State<COMessages> {
  final _input = TextEditingController();
  bool _sending = false;
  late final Stream<List<ChatMessage>>? _messageStream;
  late final String? _uid;
  late final MessagingService? _service;
  Timestamp? _lastMarkedReadAt;
  bool _markingAsRead = false;
  Timestamp? _pendingReadAt;

  @override
  void initState() {
    super.initState();
    _service = widget.liveMessaging ? MessagingService() : null;
    _uid = widget.liveMessaging ? FirebaseAuth.instance.currentUser?.uid : null;
    _messageStream = _uid != null && _uid == widget.conversation.clinicOwnerId
        ? _service?.watchMessages(widget.conversation.id)
        : null;
  }

  bool get _canSend => widget.liveMessaging
      ? _messageStream != null
      : widget.onSendMessage != null;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending || !_canSend) return;
    setState(() => _sending = true);
    try {
      if (widget.liveMessaging) {
        if (FirebaseAuth.instance.currentUser?.uid != _uid) {
          throw StateError('Your account has changed.');
        }
        await _service!.sendMessage(widget.conversation.id, text);
      } else {
        await widget.onSendMessage!(widget.conversation.id, text);
      }
      if (mounted && _input.text.trim() == text) _input.clear();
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

  bool get _canMarkRead =>
      mounted &&
      _service != null &&
      _uid != null &&
      FirebaseAuth.instance.currentUser?.uid == _uid &&
      ModalRoute.of(context)?.isCurrent == true;

  Future<void> _markMessagesAsRead(List<ChatMessage> messages) async {
    if (!_canMarkRead) return;

    for (final message in messages) {
      final sentAt = message.sentAt;
      if (message.senderId == _uid || sentAt == null) continue;
      final pending = _pendingReadAt;
      if (pending == null || sentAt.compareTo(pending) > 0) {
        _pendingReadAt = sentAt;
      }
    }

    if (_markingAsRead) return;
    final service = _service;
    if (service == null) return;
    _markingAsRead = true;
    try {
      while (_canMarkRead) {
        final next = _pendingReadAt;
        _pendingReadAt = null;
        if (next == null) break;
        final previous = _lastMarkedReadAt;
        if (previous != null && next.compareTo(previous) <= 0) continue;
        await service.markConversationAsRead(widget.conversation.id, next);
        _lastMarkedReadAt = next;
      }
    } catch (error) {
      debugPrint('Unable to update conversation read status: $error');
    } finally {
      _pendingReadAt = null;
      _markingAsRead = false;
    }
  }

  Widget _buildLiveMessages() {
    if (_messageStream == null) {
      return const Center(child: Text('Messaging is unavailable.'));
    }
    return StreamBuilder<List<ChatMessage>>(
      stream: _messageStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Could not load messages.'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        if (FirebaseAuth.instance.currentUser?.uid != _uid) {
          return const Center(child: Text('Please sign in again.'));
        }

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _markMessagesAsRead(snapshot.data!);
          }
        });

        return _buildMessageList(
          snapshot.data!
              .map(
                (message) => COChatMessage(
                  id: message.id,
                  text: message.text,
                  isFromClinic: message.senderId == _uid,
                ),
              )
              .toList(),
        );
      },
    );
  }

  Widget _buildMessageList(List<COChatMessage> messages) {
    return messages.isEmpty
        ? const Center(child: Text('No messages yet'))
        : ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            itemCount: messages.length,
            itemBuilder: (context, index) {
              final message = messages[index];
              return Align(
                alignment: message.isFromClinic
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: Container(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.76,
                  ),
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: message.isFromClinic
                        ? const Color(0xFFDDF0FF)
                        : Colors.white,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(8),
                      topRight: const Radius.circular(8),
                      bottomLeft: Radius.circular(message.isFromClinic ? 8 : 0),
                      bottomRight: Radius.circular(
                        message.isFromClinic ? 0 : 8,
                      ),
                    ),
                  ),
                  child: Text(
                    message.text,
                    style: const TextStyle(fontSize: 15),
                  ),
                ),
              );
            },
          );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF2FAFE),
    appBar: AppBar(
      title: const Text(
        'Messages',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      centerTitle: true,
      backgroundColor: const Color(0xFF3B4E92),
      foregroundColor: Colors.white,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(48),
        child: Padding(
          padding: const EdgeInsets.only(left: 24, right: 24, bottom: 20),
          child: Text(
            widget.conversation.applicantName,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 16),
          ),
        ),
      ),
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: widget.liveMessaging
                ? _buildLiveMessages()
                : _buildMessageList(widget.conversation.messages),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: TextField(
              controller: _input,
              minLines: 1,
              maxLines: 4,
              readOnly: _sending || !_canSend,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              decoration: InputDecoration(
                hintText: 'Type a message',
                filled: true,
                fillColor: Colors.white,
                helperText: !_canSend
                    ? 'Messaging will be available once connected.'
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
                ),
                suffixIcon: !_canSend
                    ? null
                    : IconButton(
                        tooltip: 'Send message',
                        onPressed: _sending ? null : _send,
                        icon: Icon(
                          _sending
                              ? Icons.hourglass_empty
                              : Icons.send_outlined,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    ),
    bottomNavigationBar: CONavigation(
      notificationsSelected: true,
      onNotifications: () => Navigator.pop(context),
      onHome: () => Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute<void>(builder: (_) => const COMainPage()),
        (route) => route.isFirst,
      ),
      onProfile: () => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const COProfile()),
      ),
    ),
  );
}
