import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/upload_utils.dart';
import '../../ui/theme.dart';
import '../../ui/widgets.dart';
import 'issue_detail_screen.dart';

class IssuesListScreen extends StatefulWidget {
  const IssuesListScreen({
    super.key,
    this.canReport = false,
    this.canManage = false,
  });

  final bool canReport;
  final bool canManage;

  @override
  State<IssuesListScreen> createState() => _IssuesListScreenState();
}

class _IssuesListScreenState extends State<IssuesListScreen> {
  Future<List<Issue>>? _future;
  bool _loaded = false;
  String _filter = 'ALL';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _future = _load();
    }
  }

  Future<List<Issue>> _load() async {
    final api = AppScope.of(context).api;
    final data = await api.get('/issues');
    return (data as List<dynamic>)
        .map((e) => Issue.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _openDetail(Issue issue) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => IssueDetailScreen(
          issueId: issue.id,
          canManage: widget.canManage,
        ),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _create() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      builder: (_) => const CreateIssueSheet(),
    );
    if (created == true && mounted) {
      showSuccessSnack(context, 'Signalement transmis à votre bailleur.');
      _reload();
    }
  }

  List<Issue> _filtered(List<Issue> issues) => switch (_filter) {
    'OPEN' => issues.where((i) => i.status == 'OPEN').toList(),
    'IN_PROGRESS' => issues.where((i) => i.status == 'IN_PROGRESS').toList(),
    'DONE' => issues
        .where((i) => i.status == 'RESOLVED' || i.status == 'CLOSED')
        .toList(),
    _ => issues,
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Signalements'),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: widget.canReport
          ? FloatingActionButton.extended(
              onPressed: _create,
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_comment_outlined),
              label: const Text('Signaler'),
            )
          : null,
      body: FutureBuilder<List<Issue>>(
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
          final all = snapshot.data ?? const <Issue>[];
          final issues = _filtered(all);

          return Column(
            children: [
              SizedBox(
                height: 54,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    _Filter(
                      label: 'Tous (${all.length})',
                      selected: _filter == 'ALL',
                      onTap: () => setState(() => _filter = 'ALL'),
                    ),
                    _Filter(
                      label: 'Ouverts',
                      selected: _filter == 'OPEN',
                      onTap: () => setState(() => _filter = 'OPEN'),
                    ),
                    _Filter(
                      label: 'En cours',
                      selected: _filter == 'IN_PROGRESS',
                      onTap: () => setState(() => _filter = 'IN_PROGRESS'),
                    ),
                    _Filter(
                      label: 'Traités',
                      selected: _filter == 'DONE',
                      onTap: () => setState(() => _filter = 'DONE'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async {
                    _reload();
                    try {
                      await _future;
                    } catch (_) {}
                  },
                  child: issues.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            const SizedBox(height: 60),
                            EmptyState(
                              icon: Icons.handyman_outlined,
                              title: 'Aucun signalement',
                              message: widget.canReport
                                  ? 'Un problème dans la cour ? Signalez-le à '
                                      'votre bailleur avec une photo.'
                                  : 'Les problèmes signalés par vos locataires '
                                      'apparaîtront ici.',
                            ),
                          ],
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                          itemCount: issues.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, index) {
                            final issue = issues[index];
                            return _IssueCard(
                              issue: issue,
                              showAuthor: !widget.canReport,
                              onTap: () => _openDetail(issue),
                            );
                          },
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Filter extends StatelessWidget {
  const _Filter({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8, top: 8, bottom: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        showCheckmark: false,
        selectedColor: AppColors.primary.withValues(alpha: 0.14),
        backgroundColor: Colors.white,
        side: BorderSide(
          color: selected ? AppColors.primary : const Color(0xFFE1E6DF),
        ),
        labelStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: selected ? AppColors.primary : AppColors.muted,
        ),
      ),
    );
  }
}

class _IssueCard extends StatelessWidget {
  const _IssueCard({
    required this.issue,
    required this.showAuthor,
    required this.onTap,
  });

  final Issue issue;
  final bool showAuthor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final lastMessage = issue.messages.isEmpty ? null : issue.messages.first;

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      issue.title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  issueStatusPill(issue.status),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 13,
                    color: AppColors.muted,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      issue.property?.name ?? '—',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                  Text(
                    shortDate(issue.createdAt),
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  StatusPill(
                    label: categoryLabel(issue.category),
                    color: AppColors.info,
                  ),
                  priorityPill(issue.priority),
                  if (issue.messageCount > 0)
                    StatusPill(
                      label:
                          '${issue.messageCount} message${issue.messageCount > 1 ? 's' : ''}',
                      color: AppColors.muted,
                      icon: Icons.chat_bubble_outline,
                    ),
                ],
              ),
              if (showAuthor && issue.author != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Par ${issue.author!.fullName}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ],
              if (lastMessage != null) ...[
                const SizedBox(height: 9),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F5F1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${lastMessage.author?.fullName ?? '—'} : ${lastMessage.body}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class CreateIssueSheet extends StatefulWidget {
  const CreateIssueSheet({super.key});

  @override
  State<CreateIssueSheet> createState() => _CreateIssueSheetState();
}

class _CreateIssueSheetState extends State<CreateIssueSheet> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();

  String _category = issueCategories.first;
  String _priority = 'MEDIUM';
  UploadFile? _photo;
  String? _photoName;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    try {
      final file = await pickUploadFile(imagesOnly: true);
      if (file == null) return;
      setState(() {
        _photo = file;
        _photoName = file.filename;
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await AppScope.of(context).api.upload(
        '/issues',
        fields: {
          'title': _title.text.trim(),
          'description': _description.text.trim(),
          'category': _category,
          'priority': _priority,
        },
        file: _photo,
        fileField: 'photo',
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD5DCD4),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Signaler un problème',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 3),
              const Text(
                'Visible par les locataires de la cour et votre bailleur.',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Titre',
                  hintText: 'Ex. Fuite d’eau dans la douche',
                ),
                validator: (value) {
                  if (value == null || value.trim().length < 3) {
                    return 'Donnez un titre court et clair.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Catégorie'),
                items: [
                  for (final category in issueCategories)
                    DropdownMenuItem(
                      value: category,
                      child: Text(categoryLabel(category)),
                    ),
                ],
                onChanged: (value) =>
                    setState(() => _category = value ?? _category),
              ),
              const SizedBox(height: 14),
              const Text(
                'Priorité',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final priority in const ['LOW', 'MEDIUM', 'HIGH', 'URGENT'])
                    ChoiceChip(
                      label: Text(priorityLabel(priority)),
                      selected: _priority == priority,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _priority = priority),
                      selectedColor: AppColors.primary.withValues(alpha: 0.14),
                      side: BorderSide(
                        color: _priority == priority
                            ? AppColors.primary
                            : const Color(0xFFE1E6DF),
                      ),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _priority == priority
                            ? AppColors.primary
                            : AppColors.muted,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _description,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  alignLabelWithHint: true,
                  hintText: 'Décrivez le problème et son emplacement…',
                ),
                validator: (value) {
                  if (value == null || value.trim().length < 5) {
                    return 'Décrivez le problème en quelques mots.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _loading ? null : _pickPhoto,
                icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                label: Text(
                  _photoName == null ? 'Ajouter une photo (facultatif)' : _photoName!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.danger,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _loading ? null : _submit,
                child: _loading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Envoyer le signalement'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
