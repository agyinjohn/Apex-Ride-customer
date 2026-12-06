import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

/// Chat with the driver during a trip. Opening it marks the driver's messages as read.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.tripId, required this.driverName, this.isDelivery = false});
  final String tripId, driverName;
  final bool isDelivery;

  /// The trip whose chat is on screen, so the trip screen does not count those messages as unread.
  static String? openTripId;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _messages = <ChatMessage>[];
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  final _subs = <StreamSubscription>[];
  bool _loading = true;
  bool _sending = false;

  Session get _session => context.read<Session>();

  List<String> get _quickReplies => [
        "I'm here",
        'Coming now',
        'Where are you?',
        widget.isDelivery ? 'Please call when you arrive' : "I'll be 2 minutes",
      ];

  @override
  void initState() {
    super.initState();
    ChatScreen.openTripId = widget.tripId;
    final rt = _session.realtime;
    _subs.add(rt.chatMessages.listen((m) {
      if (m['tripId'] != widget.tripId) return;
      final msg = ChatMessage.fromJson(m);
      if (_messages.any((x) => x.id == msg.id)) return;
      setState(() => _messages.add(msg));
      _toBottom();
      if (!msg.mine) _markRead();
    }));
    _subs.add(rt.chatReads.listen((r) {
      if (r['tripId'] != widget.tripId) return;
      final ids = Set<String>.from(r['ids'] as List);
      setState(() {
        for (final m in _messages) {
          if (ids.contains(m.id)) m.readAt ??= DateTime.now();
        }
      });
    }));
    _load();
  }

  @override
  void dispose() {
    if (ChatScreen.openTripId == widget.tripId) ChatScreen.openTripId = null;
    for (final s in _subs) {
      s.cancel();
    }
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await _session.api.get('/trips/${widget.tripId}/messages') as List;
      if (!mounted) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(res.map((m) => ChatMessage.fromJson(Map<String, dynamic>.from(m))));
        _loading = false;
      });
      _toBottom();
      _markRead();
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showError(context, e);
      }
    }
  }

  void _markRead() => _session.api.post('/trips/${widget.tripId}/messages/read').catchError((_) => null);

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      });

  Future<void> _send([String? text]) async {
    final body = (text ?? _ctrl.text).trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final res = await _session.api.post('/trips/${widget.tripId}/messages', {'body': body});
      final msg = ChatMessage.fromJson(Map<String, dynamic>.from(res));
      if (!mounted) return;
      setState(() {
        if (!_messages.any((x) => x.id == msg.id)) _messages.add(msg);
        if (text == null) _ctrl.clear();
      });
      _toBottom();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.driverName, style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(widget.isDelivery ? 'Your courier' : 'Your driver', style: TextStyle(fontSize: 13, color: textMuted(context))),
        ]),
      ),
      body: Column(children: [
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _messages.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          'Send ${widget.driverName} a message. They may be driving, so keep it short.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 16, color: textMuted(context)),
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      itemCount: _messages.length,
                      itemBuilder: (_, i) => _Bubble(_messages[i]),
                    ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              for (final q in _quickReplies)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ActionChip(label: Text(q), onPressed: _sending ? null : () => _send(q)),
                ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  maxLength: 500,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: const InputDecoration(hintText: 'Message', counterText: ''),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _sending ? null : _send,
                style: IconButton.styleFrom(backgroundColor: Brand.accent, minimumSize: const Size(52, 52)),
                icon: const Icon(Icons.send_rounded, color: Colors.white),
                tooltip: 'Send',
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.m);
  final ChatMessage m;

  @override
  Widget build(BuildContext context) {
    final mine = m.mine;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.75),
        decoration: BoxDecoration(
          color: mine ? Brand.accent : surfaceMuted(context),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(mine ? 18 : 4),
            bottomRight: Radius.circular(mine ? 4 : 18),
          ),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
          Text(m.body, style: TextStyle(fontSize: 16, color: mine ? Colors.white : null)),
          const SizedBox(height: 2),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text(DateFormat('HH:mm').format(m.createdAt.toLocal()),
                style: TextStyle(fontSize: 11, color: mine ? Colors.white70 : textMuted(context))),
            if (mine) ...[
              const SizedBox(width: 4),
              Icon(m.readAt != null ? Icons.done_all : Icons.done, size: 14, color: Colors.white70),
              if (m.readAt != null) const Text(' Read', style: TextStyle(fontSize: 11, color: Colors.white70)),
            ],
          ]),
        ]),
      ),
    );
  }
}
