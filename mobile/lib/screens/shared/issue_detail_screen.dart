import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../ui/theme.dart';
import '../../ui/widgets.dart';

class IssueDetailScreen extends StatefulWidget {
  const IssueDetailScreen({
    super.key,
    required this.issueId,
    this.canManage = false,
  });

  final String issueId;
  final bool canManage;

  @override
  State<IssueDetailScreen> createState() => _IssueDetailScreenState();
}

class _IssueDetailScreenState extends State<IssueDetailScreen> {
  Future<Issue>? _future;
  bool _loaded = false;
  final _reply = TextEditingController();
  bool _sending = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _future = _load();
    }
  }

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<Issue> _load() async {
    final data = await AppScope.of(context).api.get('/issues/${widget.issueId}');
    return Issue.fromJson(data as Map<String, dynamic>);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _sendReply() async {
    final body = _reply.text.trim();
    if (body.isEmpty) return;
    FocusScope.of(context).unfocus();

    setState(() => _sending = true);
    try {
      await AppScope.of(context).api.post(
        '/issues/${widget.issueId}/messages',
        body: {'body': body},
      );
      _reply.clear();
      _reload();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _changeStatus(String status) async {
    try {
      await AppScope.of(context).api.patch(
        '/issues/${widget.issueId}/status',
        body: {'status': status},
      );
      if (mounted) {
        showSuccessSnack(context, 'Statut mis à jour : ${issueStatusLabel(status)}');
        _reload();
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  List<PopupMenuEntry<String>> _statusActions(AppUser? me, Issue issue) {
    if (me == null) return const [];
    if (me.role == 'TENANT') {
      if (issue.status == 'RESOLVED' || issue.status == 'CLOSED') {
        return const [
          PopupMenuItem(value: 'OPEN', child: Text('Rouvrir (problème non résolu)')),
        ];
      }
      if (issue.status == 'IN_PROGRESS' || issue.status == 'OPEN') {
        return const [
          PopupMenuItem(value: 'RESOLVED', child: Text('Confirmer la résolution')),
        ];
      }
      return const [];
    }
    // Bailleur / admin : gestion complète
    return [
      for (final status in const ['OPEN', 'IN_PROGRESS', 'RESOLVED', 'CLOSED'])
        PopupMenuItem(value: status, child: Text(issueStatusLabel(status))),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Signalement'),
        actions: [
          FutureBuilder<Issue>(
            future: _future,
            builder: (context, snapshot) {
              final issue = snapshot.data;
              final me = AppScope.of(context).auth.user;
              if (issue == null) return const SizedBox.shrink();
              final items = _statusActions(me, issue);
              if (items.isEmpty) return const SizedBox.shrink();
              return PopupMenuButton<String>(
                tooltip: 'Changer le statut',
                icon: const Icon(Icons.tune),
                onSelected: _changeStatus,
                itemBuilder: (_) => items,
              );
            },
          ),
        ],
      ),
      bottomNavigationBar: _Composer(
        controller: _reply,
        sending: _sending,
        onSend: _sendReply,
      ),
      body: FutureBuilder<Issue>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return ErrorView(
              message: snapshot.error.toString(),
              onRetry: _reload,
            );
          }
          final issue = snapshot.data!;
          final me = AppScope.of(context).auth.user;

          return RefreshIndicator(
            onRefresh: () async {
              _reload();
              try {
                await _future;
              } catch (_) {}
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        issue.title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          issueStatusPill(issue.status),
                          priorityPill(issue.priority),
                          StatusPill(
                            label: categoryLabel(issue.category),
                            color: AppColors.info,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      InfoRow(
                        label: 'Cour',
                        value: issue.property?.name ?? '—',
                      ),
                      InfoRow(
                        label: 'Adresse',
                        value: issue.property?.address ?? '—',
                      ),
                      InfoRow(
                        label: 'Signalé par',
                        value: issue.author?.fullName ?? '—',
                      ),
                      InfoRow(label: 'Date', value: longDate(issue.createdAt)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SectionCard(
                  title: 'Description',
                  child: Text(
                    issue.description,
                    style: const TextStyle(
                      fontSize: 13.5,
                      height: 1.45,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Conversation (${issue.messages.length})',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 10),
                if (issue.messages.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: Text(
                      'Aucun message pour le moment. Écrivez ci-dessous pour '
                      'échanger sur ce problème.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                    ),
                  )
                else
                  for (final message in issue.messages) ...[
                    _MessageBubble(
                      message: message,
                      isMine: message.author?.id == me?.id,
                    ),
                    const SizedBox(height: 8),
                  ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.isMine});

  final IssueMessage message;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isMine ? AppColors.primary : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(14),
            topRight: const Radius.circular(14),
            bottomLeft: Radius.circular(isMine ? 14 : 3),
            bottomRight: Radius.circular(isMine ? 3 : 14),
          ),
          border: isMine ? null : Border.all(color: const Color(0xFFE7EBE5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isMine
                  ? 'Moi'
                  : '${message.author?.fullName ?? '—'}'
                        '${message.author != null ? ' · ${roleLabel(message.author!.role)}' : ''}',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: isMine
                    ? Colors.white.withValues(alpha: 0.85)
                    : AppColors.primary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              message.body,
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: isMine ? Colors.white : AppColors.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              shortDate(message.createdAt),
              style: TextStyle(
                fontSize: 9.5,
                color: isMine
                    ? Colors.white.withValues(alpha: 0.7)
                    : AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.sending,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Color(0xFFE7EBE5))),
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend(),
                decoration: const InputDecoration(
                  hintText: 'Écrire un message…',
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: sending ? null : onSend,
              style: IconButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              icon: sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send_rounded, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}
