import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../ui/theme.dart';
import '../../ui/widgets.dart';

class LandlordPropertiesScreen extends StatefulWidget {
  const LandlordPropertiesScreen({super.key});

  @override
  State<LandlordPropertiesScreen> createState() =>
      _LandlordPropertiesScreenState();
}

class _LandlordPropertiesScreenState extends State<LandlordPropertiesScreen> {
  Future<List<PropertyInfo>>? _future;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _future = _load();
    }
  }

  Future<List<PropertyInfo>> _load() async {
    final data = await AppScope.of(context).api.get('/properties');
    return (data as List<dynamic>)
        .map((e) => PropertyInfo.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _createProperty() async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => const CreatePropertyDialog(),
    );
    if (created == true && mounted) {
      showSuccessSnack(context, 'Cour créée.');
      _reload();
    }
  }

  Future<void> _addUnit(PropertyInfo property) async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => CreateUnitDialog(property: property),
    );
    if (created == true && mounted) {
      showSuccessSnack(context, 'Logement ajouté.');
      _reload();
    }
  }

  Future<void> _editProperty(PropertyInfo property) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => CreatePropertyDialog(property: property),
    );
    if (saved == true && mounted) {
      showSuccessSnack(context, 'Cour modifiée.');
      _reload();
    }
  }

  Future<void> _editUnit(PropertyInfo property, UnitInfo unit) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => EditUnitDialog(property: property, unit: unit),
    );
    if (saved == true && mounted) {
      showSuccessSnack(context, 'Logement modifié.');
      _reload();
    }
  }

  Future<void> _editRent(UnitInfo unit) async {
    final lease = unit.activeLease;
    if (lease == null) return;

    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => EditLeaseRentDialog(unit: unit, lease: lease),
    );
    if (saved == true && mounted) {
      showSuccessSnack(context, 'Loyer du bail mis à jour.');
      _reload();
    }
  }

  Future<void> _assignLease(PropertyInfo property, UnitInfo unit) async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => AssignLeaseDialog(unit: unit),
    );
    if (created == true && mounted) {
      showSuccessSnack(context, 'Locataire rattaché au logement ${unit.label}.');
      _reload();
    }
  }

  Future<void> _endLease(UnitInfo unit) async {
    final lease = unit.activeLease;
    if (lease == null) return;

    final confirmed = await confirmDialog(
      context,
      title: 'Clôturer le bail',
      message:
          'Le bail de ${lease.tenant?.fullName ?? 'ce locataire'} pour le '
          'logement ${unit.label} sera terminé aujourd’hui.',
      confirmLabel: 'Clôturer',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    try {
      await AppScope.of(context).api.patch('/leases/${lease.id}/end', body: {});
      if (mounted) {
        showSuccessSnack(context, 'Bail clôturé.');
        _reload();
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _deleteProperty(PropertyInfo property) async {
    final confirmed = await confirmDialog(
      context,
      title: 'Supprimer la cour',
      message:
          '« ${property.name} », ses logements, baux et paiements seront '
          'supprimés. Cette action est irréversible.',
      confirmLabel: 'Supprimer',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    try {
      await AppScope.of(context).api.delete('/properties/${property.id}');
      if (mounted) {
        showSuccessSnack(context, 'Cour supprimée.');
        _reload();
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mes cours'),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createProperty,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_home_work_outlined),
        label: const Text('Nouvelle cour'),
      ),
      body: FutureBuilder<List<PropertyInfo>>(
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
          final properties = snapshot.data ?? const <PropertyInfo>[];
          if (properties.isEmpty) {
            return const EmptyState(
              icon: Icons.apartment_outlined,
              title: 'Aucune cour enregistrée',
              message:
                  'Créez votre première cour, ajoutez ses logements, puis '
                  'rattachez vos locataires avec leur numéro de téléphone.',
            );
          }

          return RefreshIndicator(
            onRefresh: () async {
              _reload();
              try {
                await _future;
              } catch (_) {}
            },
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
              itemCount: properties.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (_, index) {
                final property = properties[index];
                return _PropertyCard(
                  property: property,
                  onAddUnit: () => _addUnit(property),
                  onAssign: (unit) => _assignLease(property, unit),
                  onEndLease: _endLease,
                  onEditProperty: () => _editProperty(property),
                  onEditUnit: (unit) => _editUnit(property, unit),
                  onEditRent: _editRent,
                  onDelete: () => _deleteProperty(property),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _PropertyCard extends StatelessWidget {
  const _PropertyCard({
    required this.property,
    required this.onAddUnit,
    required this.onAssign,
    required this.onEndLease,
    required this.onEditProperty,
    required this.onEditUnit,
    required this.onEditRent,
    required this.onDelete,
  });

  final PropertyInfo property;
  final VoidCallback onAddUnit;
  final ValueChanged<UnitInfo> onAssign;
  final ValueChanged<UnitInfo> onEndLease;
  final VoidCallback onEditProperty;
  final ValueChanged<UnitInfo> onEditUnit;
  final ValueChanged<UnitInfo> onEditRent;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.apartment,
                    color: AppColors.primary,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        property.name,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      Text(
                        [property.address, property.city]
                            .where((e) => e.isNotEmpty)
                            .join(', '),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Options',
                  onSelected: (value) {
                    if (value == 'unit') onAddUnit();
                    if (value == 'edit') onEditProperty();
                    if (value == 'delete') onDelete();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'edit',
                      child: Text('Modifier la cour'),
                    ),
                    PopupMenuItem(
                      value: 'unit',
                      child: Text('Ajouter un logement'),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text('Supprimer la cour'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                StatusPill(
                  label:
                      '${property.occupiedUnits}/${property.totalUnits} occupé(s)',
                  color: AppColors.info,
                  icon: Icons.meeting_room_outlined,
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (property.units.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F5F1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Aucun logement. Ajoutez-en un pour rattacher un locataire.',
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              )
            else
              for (final unit in property.units) ...[
                _UnitTile(
                  unit: unit,
                  onAssign: () => onAssign(unit),
                  onEndLease: () => onEndLease(unit),
                  onEdit: () => onEditUnit(unit),
                  onEditRent: () => onEditRent(unit),
                ),
                const SizedBox(height: 8),
              ],
            const SizedBox(height: 4),
            OutlinedButton.icon(
              onPressed: onAddUnit,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Ajouter un logement'),
            ),
          ],
        ),
      ),
    );
  }
}

class _UnitTile extends StatelessWidget {
  const _UnitTile({
    required this.unit,
    required this.onAssign,
    required this.onEndLease,
    required this.onEdit,
    required this.onEditRent,
  });

  final UnitInfo unit;
  final VoidCallback onAssign;
  final VoidCallback onEndLease;
  final VoidCallback onEdit;
  final VoidCallback onEditRent;

  @override
  Widget build(BuildContext context) {
    final lease = unit.activeLease;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9F6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE7EBE5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      unit.label,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      money(lease?.monthlyRent ?? unit.monthlyRent),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  lease?.tenant == null
                      ? 'Logement libre'
                      : 'Locataire : ${lease!.tenant!.fullName}',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: lease?.tenant == null
                        ? AppColors.muted
                        : AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Options du logement',
            icon: const Icon(Icons.more_horiz, size: 20),
            onSelected: (value) {
              if (value == 'assign') onAssign();
              if (value == 'end') onEndLease();
              if (value == 'edit') onEdit();
              if (value == 'rent') onEditRent();
            },
            itemBuilder: (_) => [
              if (lease == null)
                const PopupMenuItem(
                  value: 'assign',
                  child: Text('Rattacher un locataire'),
                )
              else
                const PopupMenuItem(
                  value: 'end',
                  child: Text('Clôturer le bail'),
                ),
              const PopupMenuItem(
                value: 'edit',
                child: Text('Modifier le logement'),
              ),
              if (lease != null)
                const PopupMenuItem(
                  value: 'rent',
                  child: Text('Modifier le loyer du bail'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class CreatePropertyDialog extends StatefulWidget {
  const CreatePropertyDialog({super.key, this.property});

  final PropertyInfo? property;

  @override
  State<CreatePropertyDialog> createState() => _CreatePropertyDialogState();
}

class _CreatePropertyDialogState extends State<CreatePropertyDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _address;
  late final TextEditingController _city;
  bool _loading = false;
  String? _error;

  bool get _isEdit => widget.property != null;

  @override
  void initState() {
    super.initState();
    final property = widget.property;
    _name = TextEditingController(text: property?.name ?? '');
    _address = TextEditingController(text: property?.address ?? '');
    _city = TextEditingController(text: property?.city ?? 'Ouagadougou');
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _city.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final body = {
        'name': _name.text.trim(),
        'address': _address.text.trim(),
        'city': _city.text.trim(),
      };
      if (_isEdit) {
        await AppScope.of(
          context,
        ).api.patch('/properties/${widget.property!.id}', body: body);
      } else {
        await AppScope.of(context).api.post('/properties', body: body);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEdit ? 'Modifier la cour' : 'Nouvelle cour'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nom de la cour',
                  hintText: 'Ex. Cour ESF-2',
                ),
                validator: (value) => value == null || value.trim().length < 2
                    ? 'Nom trop court.'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _address,
                decoration: const InputDecoration(
                  labelText: 'Adresse',
                  hintText: 'Secteur, rue, porte',
                ),
                validator: (value) => value == null || value.trim().length < 2
                    ? 'Adresse requise.'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _city,
                decoration: const InputDecoration(labelText: 'Ville'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Ville requise.'
                    : null,
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.danger,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _loading ? null : _submit,
          child: _loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(_isEdit ? 'Enregistrer' : 'Créer'),
        ),
      ],
    );
  }
}

class CreateUnitDialog extends StatefulWidget {
  const CreateUnitDialog({super.key, required this.property});

  final PropertyInfo property;

  @override
  State<CreateUnitDialog> createState() => _CreateUnitDialogState();
}

class _CreateUnitDialogState extends State<CreateUnitDialog> {
  final _formKey = GlobalKey<FormState>();
  final _label = TextEditingController();
  final _rent = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    _rent.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AppScope.of(context).api.post(
        '/properties/${widget.property.id}/units',
        body: {
          'label': _label.text.trim(),
          'monthlyRent': int.parse(_rent.text.trim()),
        },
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
    return AlertDialog(
      title: Text('Logement — ${widget.property.name}'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _label,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Libellé',
                hintText: 'Ex. Logement C',
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Libellé requis.'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _rent,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Loyer mensuel',
                suffixText: 'FCFA',
              ),
              validator: (value) {
                final rent = int.tryParse(value?.trim() ?? '');
                if (rent == null || rent <= 0) return 'Montant invalide.';
                return null;
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(fontSize: 12, color: AppColors.danger),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _loading ? null : _submit,
          child: _loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Ajouter'),
        ),
      ],
    );
  }
}

class EditUnitDialog extends StatefulWidget {
  const EditUnitDialog({
    super.key,
    required this.property,
    required this.unit,
  });

  final PropertyInfo property;
  final UnitInfo unit;

  @override
  State<EditUnitDialog> createState() => _EditUnitDialogState();
}

class _EditUnitDialogState extends State<EditUnitDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _label;
  late final TextEditingController _rent;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _label = TextEditingController(text: widget.unit.label);
    _rent = TextEditingController(text: widget.unit.monthlyRent.toString());
  }

  @override
  void dispose() {
    _label.dispose();
    _rent.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AppScope.of(context).api.patch(
        '/properties/${widget.property.id}/units/${widget.unit.id}',
        body: {
          'label': _label.text.trim(),
          'monthlyRent': int.parse(_rent.text.trim()),
        },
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
    final occupied = widget.unit.activeLease != null;

    return AlertDialog(
      title: Text('Logement — ${widget.unit.label}'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _label,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Libellé'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Libellé requis.'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _rent,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: occupied
                      ? 'Loyer de référence'
                      : 'Loyer mensuel',
                  suffixText: 'FCFA',
                ),
                validator: (value) {
                  final rent = int.tryParse(value?.trim() ?? '');
                  if (rent == null || rent <= 0) return 'Montant invalide.';
                  return null;
                },
              ),
              if (occupied) ...[
                const SizedBox(height: 8),
                const Text(
                  'Le bail en cours garde son loyer. Pour changer le montant '
                  'payé par le locataire actuel, utilisez « Modifier le loyer '
                  'du bail ».',
                  style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.danger,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _loading ? null : _submit,
          child: _loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class EditLeaseRentDialog extends StatefulWidget {
  const EditLeaseRentDialog({
    super.key,
    required this.unit,
    required this.lease,
  });

  final UnitInfo unit;
  final Lease lease;

  @override
  State<EditLeaseRentDialog> createState() => _EditLeaseRentDialogState();
}

class _EditLeaseRentDialogState extends State<EditLeaseRentDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _rent;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _rent = TextEditingController(text: widget.lease.monthlyRent.toString());
  }

  @override
  void dispose() {
    _rent.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AppScope.of(context).api.patch(
        '/leases/${widget.lease.id}/rent',
        body: {'monthlyRent': int.parse(_rent.text.trim())},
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
    return AlertDialog(
      title: Text('Loyer — ${widget.unit.label}'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Le nouveau montant s’appliquera aux prochains paiements de ce '
              'bail.',
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _rent,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Loyer mensuel du bail',
                suffixText: 'FCFA',
              ),
              validator: (value) {
                final rent = int.tryParse(value?.trim() ?? '');
                if (rent == null || rent <= 0) return 'Montant invalide.';
                return null;
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(fontSize: 12, color: AppColors.danger),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _loading ? null : _submit,
          child: _loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class AssignLeaseDialog extends StatefulWidget {
  const AssignLeaseDialog({super.key, required this.unit});

  final UnitInfo unit;

  @override
  State<AssignLeaseDialog> createState() => _AssignLeaseDialogState();
}

class _AssignLeaseDialogState extends State<AssignLeaseDialog> {
  final _formKey = GlobalKey<FormState>();
  final _phone = TextEditingController(text: '+226');
  late final TextEditingController _rent = TextEditingController(
    text: widget.unit.monthlyRent.toString(),
  );
  DateTime _startDate = DateTime.now();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _rent.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: 'Début du bail',
    );
    if (picked != null) setState(() => _startDate = picked);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AppScope.of(context).api.post(
        '/leases',
        body: {
          'unitId': widget.unit.id,
          'tenantPhone': _phone.text.trim(),
          'monthlyRent': int.parse(_rent.text.trim()),
          'startDate': _startDate.toIso8601String(),
        },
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
    return AlertDialog(
      title: Text('Rattacher — ${widget.unit.label}'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Le locataire doit déjà avoir créé son compte avec ce numéro.',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Téléphone du locataire',
                  hintText: '+22670000000',
                ),
                validator: (value) {
                  final phone = value?.trim() ?? '';
                  if (!RegExp(r'^\+?[0-9]{8,15}$').hasMatch(phone)) {
                    return 'Numéro invalide.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _rent,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Loyer mensuel',
                  suffixText: 'FCFA',
                ),
                validator: (value) {
                  final rent = int.tryParse(value?.trim() ?? '');
                  if (rent == null || rent <= 0) return 'Montant invalide.';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.calendar_today_outlined, size: 17),
                label: Text('Début du bail : ${shortDate(_startDate)}'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.danger,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _loading ? null : _submit,
          child: _loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Rattacher'),
        ),
      ],
    );
  }
}
