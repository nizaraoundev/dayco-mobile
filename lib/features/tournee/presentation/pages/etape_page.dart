import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_theme.dart';
import '../../data/tournee_models.dart';
import '../tournee_controller.dart';
import '../widgets/tournee_widgets.dart';
import 'activite_form_page.dart';

/// One stop: directions, check-in, activities, then finish / not done / postpone.
class EtapePage extends StatelessWidget {
  const EtapePage({super.key, required this.etapeId});

  final String etapeId;

  @override
  Widget build(BuildContext context) {
    final c = TourneeController.to;
    return Obx(() {
      final p = c.programme.value;
      final idx = p?.etapes.indexWhere((e) => e.id == etapeId) ?? -1;
      if (p == null || idx < 0) {
        return Scaffold(appBar: AppBar(), body: const Center(child: Text('Étape introuvable.')));
      }
      final e = p.etapes[idx];
      final open = p.isOpen && p.isToday;
      final onSite = e.statut == EtapeStatut.EN_COURS;
      return Scaffold(
        backgroundColor: ColorManager.surfaceColor,
        appBar: AppBar(title: Text('Étape ${idx + 1}')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 120),
          children: [
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      StepNumber(number: idx + 1, color: etapeColor(e.statut), size: 34),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(e.libelleCible, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      ),
                      StatusChip(label: e.statut.label, color: etapeColor(e.statut)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _info(Icons.flag_outlined, Referentiels.objectifs[e.objectif] ?? 'Visite'),
                  if (hhmm(e.heurePrevue).isNotEmpty)
                    _info(Icons.schedule, 'Prévu à ${hhmm(e.heurePrevue)}'
                        '${e.dureePrevueMinutes != null ? ' · ${e.dureePrevueMinutes} min' : ''}'),
                  if ((e.adresse ?? e.ville) != null)
                    _info(Icons.place_outlined, [e.adresse, e.ville].whereType<String>().join(', ')),
                  if (e.checkInAt != null)
                    _info(Icons.login, 'Arrivée ${timeOf(e.checkInAt)}'
                        '${e.checkOutAt != null ? ' · départ ${timeOf(e.checkOutAt)}' : ''}'),
                  if (e.horsZone)
                    _info(Icons.warning_amber_rounded,
                        'Check-in hors zone${e.distanceCibleM != null ? ' (${e.distanceCibleM!.round()} m)' : ''}',
                        color: const Color(0xFFC2410C)),
                  if ((e.consigne ?? '').isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: ColorManager.warningSurface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text('Consigne : ${e.consigne}', style: const TextStyle(color: ColorManager.onWarningSurface)),
                    ),
                  ],
                  if (e.motifNonRealisation != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Motif : ${Referentiels.motifs[e.motifNonRealisation] ?? e.motifNonRealisation}'
                      '${e.commentaireStatut != null ? ' — ${e.commentaireStatut}' : ''}',
                      style: const TextStyle(color: ColorManager.neutralGray),
                    ),
                  ],
                  if (e.motifNonRealisation == null && (e.commentaireStatut ?? '').isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: ColorManager.successSurface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text('Note de visite : ${e.commentaireStatut}',
                          style: const TextStyle(color: ColorManager.onSuccessSurface)),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (open && !e.statut.isDone) _actions(context, c, e, onSite),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('Activités', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const Spacer(),
                if (open && onSite)
                  TextButton.icon(
                    onPressed: () => _pickActivite(context, e),
                    icon: const Icon(Icons.add),
                    label: const Text('Ajouter'),
                  ),
              ],
            ),
            if (e.activites.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  onSite ? 'Ajoutez au moins une activité (visite, commande, règlement…) avant de terminer.' : 'Aucune activité.',
                  style: const TextStyle(color: ColorManager.neutralGray),
                ),
              ),
            for (final a in e.activites) _ActiviteCard(a: a, canDelete: open && onSite, onDelete: () => c.deleteActivite(e, a)),
          ],
        ),
        bottomNavigationBar: open && onSite
            ? SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                          onPressed: () => _pickActivite(context, e),
                          icon: const Icon(Icons.post_add),
                          label: const Text('Activité'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(50),
                            backgroundColor: ColorManager.successColor,
                          ),
                          onPressed: c.busy.value
                              ? null
                              : () => e.activites.isEmpty ? _faite(context, c, e) : c.checkOutEtTerminer(e),
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Terminer la visite'),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : null,
      );
    });
  }

  Widget _info(IconData icon, String text, {Color? color}) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color ?? ColorManager.neutralGray),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: TextStyle(color: color))),
          ],
        ),
      );

  Widget _actions(BuildContext context, TourneeController c, Etape e, bool onSite) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!onSite) ...[
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: ColorManager.successColor,
            ),
            onPressed: c.busy.value ? null : () => _faite(context, c, e),
            icon: const Icon(Icons.task_alt),
            label: const Text('Marquer la visite comme faite',
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (e.hasPosition)
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    onPressed: () => _itineraire(c, e),
                    icon: const Icon(Icons.directions),
                    label: const Text('Itinéraire'),
                  ),
                ),
              if (e.hasPosition) const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  onPressed: c.busy.value ? null : () => c.checkIn(e),
                  icon: const Icon(Icons.where_to_vote_outlined),
                  label: const Text('Je suis arrivé'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        Row(
          children: [
            Expanded(
              child: TextButton.icon(
                onPressed: () => _motif(context, c, e, EtapeStatut.NON_REALISEE),
                icon: const Icon(Icons.block, color: ColorManager.errorColor),
                label: const Text('Non réalisée', style: TextStyle(color: ColorManager.errorColor)),
              ),
            ),
            Expanded(
              child: TextButton.icon(
                onPressed: () => _motif(context, c, e, EtapeStatut.REPORTEE),
                icon: const Icon(Icons.event_repeat, color: Color(0xFFB45309)),
                label: const Text('Reporter', style: TextStyle(color: Color(0xFFB45309))),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// One tap "done" with an optional note about the visit.
  Future<void> _faite(BuildContext context, TourneeController c, Etape e) async {
    final note = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.viewInsetsOf(ctx).bottom + 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Visite faite · ${e.libelleCible}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text('Ajoutez une note pour votre responsable (facultatif).',
                style: TextStyle(color: ColorManager.neutralGray)),
            const SizedBox(height: 12),
            TextField(
              controller: note,
              autofocus: true,
              maxLines: 4,
              minLines: 2,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Ex. : client satisfait, commande prévue la semaine prochaine…',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                backgroundColor: ColorManager.successColor,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.check),
              label: const Text('Valider'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await c.faite(e, note: note.text);
  }

  Future<void> _itineraire(TourneeController c, Etape e) async {
    if (e.statut == EtapeStatut.A_FAIRE) await c.enRoute(e);
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${e.latitude},${e.longitude}&travelmode=driving',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _motif(BuildContext context, TourneeController c, Etape e, EtapeStatut statut) async {
    String? motif;
    final commentaire = TextEditingController();
    DateTime? date;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.viewInsetsOf(ctx).bottom + 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                statut == EtapeStatut.REPORTEE ? 'Reporter la visite' : 'Visite non réalisée',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: Referentiels.motifs.entries
                    .map((m) => ChoiceChip(
                          label: Text(m.value),
                          selected: motif == m.key,
                          onSelected: (_) => setState(() => motif = m.key),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: commentaire,
                decoration: InputDecoration(labelText: motif == 'AUTRE' ? 'Précisez *' : 'Commentaire'),
                maxLines: 2,
              ),
              if (statut == EtapeStatut.REPORTEE) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final now = DateTime.now();
                    final picked = await showDatePicker(
                      context: ctx,
                      firstDate: now.add(const Duration(days: 1)),
                      lastDate: now.add(const Duration(days: 60)),
                      initialDate: now.add(const Duration(days: 1)),
                    );
                    if (picked != null) setState(() => date = picked);
                  },
                  icon: const Icon(Icons.event),
                  label: Text(date == null ? 'Date souhaitée (facultatif)' : 'Reportée au ${isoDay(date!)}'),
                ),
              ],
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () {
                  if (motif == null) return;
                  if (motif == 'AUTRE' && commentaire.text.trim().isEmpty) return;
                  Navigator.pop(ctx, true);
                },
                child: const Text('Valider'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true || motif == null) return;
    final text = commentaire.text.trim().isEmpty ? null : commentaire.text.trim();
    if (statut == EtapeStatut.REPORTEE) {
      await c.reporter(e, motif: motif!, commentaire: text, date: date == null ? null : isoDay(date!));
    } else {
      await c.nonRealisee(e, motif: motif!, commentaire: text);
    }
  }

  Future<void> _pickActivite(BuildContext context, Etape e) async {
    final type = await showModalBottomSheet<TypeActivite>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final t in TypeActivite.values)
              ListTile(
                leading: Icon(_icon(t), color: ColorManager.primaryColor),
                title: Text(t.label),
                onTap: () => Navigator.pop(ctx, t),
              ),
          ],
        ),
      ),
    );
    if (type != null) Get.to(() => ActiviteFormPage(etape: e, type: type));
  }

  static IconData _icon(TypeActivite t) => switch (t) {
        TypeActivite.VISITE_CLIENT => Icons.handshake_outlined,
        TypeActivite.COMMANDE_CLIENT => Icons.shopping_cart_outlined,
        TypeActivite.REGLEMENT_CLIENT => Icons.payments_outlined,
        TypeActivite.LIVRAISON_CLIENT => Icons.local_shipping_outlined,
        TypeActivite.PROSPECTION => Icons.person_search_outlined,
        TypeActivite.AUTRE_REMARQUE => Icons.sticky_note_2_outlined,
      };
}

class _ActiviteCard extends StatelessWidget {
  const _ActiviteCard({required this.a, required this.canDelete, required this.onDelete});

  final Activite a;
  final bool canDelete;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final details = a.donnees.entries
        .where((d) => d.value != null && d.value.toString().isNotEmpty)
        .map((d) => '${d.key}: ${d.value}')
        .join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SectionCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(EtapePage._icon(a.type), color: ColorManager.primaryColor),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(a.type.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                      if (a.montant != null) ...[
                        const SizedBox(width: 8),
                        Text('${a.montant!.toStringAsFixed(3)} TND',
                            style: const TextStyle(color: ColorManager.successColor, fontWeight: FontWeight.w700)),
                      ],
                      const Spacer(),
                      if (a.pending) const Icon(Icons.cloud_upload_outlined, size: 16, color: ColorManager.warningColor),
                      Text(' ${timeOf(a.createdAt)}', style: const TextStyle(color: ColorManager.neutralGray, fontSize: 12)),
                    ],
                  ),
                  if (details.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(details, style: const TextStyle(fontSize: 12.5, color: ColorManager.neutralGray)),
                    ),
                  if ((a.commentaire ?? '').isNotEmpty)
                    Padding(padding: const EdgeInsets.only(top: 4), child: Text(a.commentaire!)),
                  if (a.pieces.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('📎 ${a.pieces.length} pièce(s) jointe(s)', style: const TextStyle(fontSize: 12)),
                    ),
                ],
              ),
            ),
            if (canDelete)
              IconButton(
                tooltip: 'Supprimer',
                icon: const Icon(Icons.delete_outline, color: ColorManager.neutralGray),
                onPressed: () async {
                  final ok = await Get.dialog<bool>(AlertDialog(
                    title: const Text("Supprimer l'activité ?"),
                    actions: [
                      TextButton(onPressed: () => Get.back(result: false), child: const Text('Annuler')),
                      FilledButton(onPressed: () => Get.back(result: true), child: const Text('Supprimer')),
                    ],
                  ));
                  if (ok == true) onDelete();
                },
              ),
          ],
        ),
      ),
    );
  }
}
