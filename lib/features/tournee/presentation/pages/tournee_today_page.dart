import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../core/theme/app_theme.dart';
import '../../data/tournee_models.dart';
import '../tournee_controller.dart';
import '../widgets/tournee_widgets.dart';
import 'cloture_page.dart';
import 'etape_page.dart';
import 'tournee_history_page.dart';

/// "Ma tournée du jour": the circuit on a map, the ordered stops and the
/// day's actions (start, off-programme stop, reorder, close).
class TourneeTodayPage extends StatelessWidget {
  const TourneeTodayPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = TourneeController.to;
    return Scaffold(
      backgroundColor: ColorManager.surfaceColor,
      appBar: AppBar(
        title: const Text('Ma tournée du jour'),
        actions: [
          IconButton(
            tooltip: 'Historique',
            icon: const Icon(Icons.history),
            onPressed: () => Get.to(() => const TourneeHistoryPage()),
          ),
          IconButton(tooltip: 'Actualiser', icon: const Icon(Icons.refresh), onPressed: () => c.load()),
        ],
      ),
      body: Obx(() {
        final p = c.programme.value;
        if (p == null) {
          if (c.loading.value) return const Center(child: CircularProgressIndicator());
          return _Empty(error: c.error.value, onRetry: c.load);
        }
        return RefreshIndicator(
          onRefresh: c.load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 120),
            children: [
              _Header(p: p, controller: c),
              const SizedBox(height: 12),
              if (p.etapes.any((e) => e.hasPosition)) ...[
                _CircuitMap(p: p),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Text('Étapes', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const Spacer(),
                  if (p.isOpen && p.autoriseReordonnancement && p.etapes.length > 1)
                    TextButton.icon(
                      onPressed: () => _reorder(context, c, p),
                      icon: const Icon(Icons.swap_vert, size: 18),
                      label: const Text('Réordonner'),
                    ),
                ],
              ),
              for (var i = 0; i < p.etapes.length; i++)
                _EtapeTile(
                  etape: p.etapes[i],
                  index: i,
                  onTap: () => Get.to(() => EtapePage(etapeId: p.etapes[i].id)),
                ),
              if (p.isOpen && p.autoriseEtapesHorsProgramme)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: OutlinedButton.icon(
                    onPressed: () => _horsProgramme(context, c),
                    icon: const Icon(Icons.add_location_alt_outlined),
                    label: const Text('Ajouter une étape hors programme'),
                  ),
                ),
            ],
          ),
        );
      }),
      bottomNavigationBar: Obx(() {
        final p = c.programme.value;
        if (p == null || !p.isToday) return const SizedBox.shrink();
        if (p.statut == ProgrammeStatut.PUBLIE) {
          return _BottomAction(
            label: 'Démarrer la tournée',
            icon: Icons.play_arrow_rounded,
            busy: c.busy.value,
            onPressed: c.demarrer,
          );
        }
        if (p.statut == ProgrammeStatut.EN_COURS) {
          final left = p.etapes.where((e) => !e.statut.isDone).length;
          return _BottomAction(
            label: left == 0 ? 'Clôturer la journée' : 'Clôturer ($left étape${left > 1 ? 's' : ''} à traiter)',
            icon: Icons.flag_outlined,
            busy: c.busy.value,
            color: left == 0 ? ColorManager.successColor : ColorManager.neutralGray,
            onPressed: () {
              if (left > 0) {
                Get.snackbar('Clôture impossible',
                    'Terminez, reportez ou marquez non réalisées toutes les étapes avant de clôturer.',
                    snackPosition: SnackPosition.BOTTOM);
                return;
              }
              Get.to(() => const CloturePage());
            },
          );
        }
        return const SizedBox.shrink();
      }),
    );
  }

  Future<void> _reorder(BuildContext context, TourneeController c, Programme p) async {
    final items = [...p.etapes];
    final result = await showModalBottomSheet<List<Etape>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(ctx).height * 0.7,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text('Glissez pour changer l\'ordre', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  child: ReorderableListView(
                    onReorder: (from, to) => setState(() {
                      if (to > from) to--;
                      items.insert(to, items.removeAt(from));
                    }),
                    children: [
                      for (var i = 0; i < items.length; i++)
                        ListTile(
                          key: ValueKey(items[i].id),
                          leading: StepNumber(number: i + 1, color: etapeColor(items[i].statut)),
                          title: Text(items[i].libelleCible),
                          trailing: const Icon(Icons.drag_handle),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(onPressed: () => Navigator.pop(ctx, items), child: const Text('Enregistrer')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (result != null) await c.reorder(result);
  }

  Future<void> _horsProgramme(BuildContext context, TourneeController c) async {
    final libelle = TextEditingController();
    final consigne = TextEditingController();
    var type = 'PROSPECT';
    var objectif = 'PROSPECTION';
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
              const Text('Étape hors programme', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              const Text('Placée à votre position actuelle.', style: TextStyle(color: ColorManager.neutralGray)),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'PROSPECT', label: Text('Prospect')),
                  ButtonSegment(value: 'POINT_LIBRE', label: Text('Point libre')),
                ],
                selected: {type},
                onSelectionChanged: (s) => setState(() => type = s.first),
              ),
              const SizedBox(height: 10),
              TextField(controller: libelle, decoration: const InputDecoration(labelText: 'Nom *')),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: objectif,
                decoration: const InputDecoration(labelText: 'Objectif'),
                items: Referentiels.objectifs.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => setState(() => objectif = v ?? objectif),
              ),
              const SizedBox(height: 10),
              TextField(controller: consigne, decoration: const InputDecoration(labelText: 'Note')),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  if (libelle.text.trim().isEmpty) return;
                  Navigator.pop(ctx, true);
                },
                child: const Text('Ajouter'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    Position? pos;
    try {
      pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)),
      );
    } catch (_) {
      pos = await Geolocator.getLastKnownPosition();
    }
    await c.addEtape({
      'cibleType': type,
      'libelleCible': libelle.text.trim(),
      'objectif': objectif,
      if (consigne.text.trim().isNotEmpty) 'consigne': consigne.text.trim(),
      if (pos != null) 'latitude': pos.latitude,
      if (pos != null) 'longitude': pos.longitude,
    });
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.p, required this.controller});

  final Programme p;
  final TourneeController controller;

  @override
  Widget build(BuildContext context) {
    final progress = p.total == 0 ? 0.0 : p.done / p.total;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  p.libelle ?? 'Tournée',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
              StatusChip(
                label: p.statut.label,
                color: switch (p.statut) {
                  ProgrammeStatut.EN_COURS => ColorManager.warningColor,
                  ProgrammeStatut.CLOTURE => ColorManager.successColor,
                  ProgrammeStatut.ANNULE => ColorManager.errorColor,
                  _ => ColorManager.primaryColor,
                },
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(jourLong(p.date), style: const TextStyle(color: ColorManager.neutralGray)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 8,
                    backgroundColor: ColorManager.surfaceColor,
                    color: ColorManager.successColor,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text('${p.done}/${p.total}', style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 10),
          Obx(() => Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (controller.tracking.value)
                    const _Pill(icon: Icons.my_location, text: 'Position partagée', color: ColorManager.successColor),
                  if (controller.pending.value > 0)
                    _Pill(
                      icon: Icons.cloud_upload_outlined,
                      text: '${controller.pending.value} action(s) en attente d\'envoi',
                      color: ColorManager.warningColor,
                    ),
                  if (controller.offline.value && controller.pending.value == 0)
                    const _Pill(icon: Icons.cloud_off, text: 'Hors ligne', color: ColorManager.neutralGray),
                ],
              )),
          if ((p.consignes ?? '').isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: ColorManager.infoSurface, borderRadius: BorderRadius.circular(10)),
              child: Text('Consignes : ${p.consignes}', style: const TextStyle(color: ColorManager.onInfoSurface)),
            ),
          ],
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _CircuitMap extends StatelessWidget {
  const _CircuitMap({required this.p});

  final Programme p;

  double _hue(EtapeStatut s) => switch (s) {
        EtapeStatut.TERMINEE || EtapeStatut.VALIDEE => BitmapDescriptor.hueGreen,
        EtapeStatut.EN_COURS => BitmapDescriptor.hueOrange,
        EtapeStatut.EN_ROUTE => BitmapDescriptor.hueAzure,
        EtapeStatut.NON_REALISEE || EtapeStatut.REPORTEE => BitmapDescriptor.hueRed,
        EtapeStatut.A_FAIRE => BitmapDescriptor.hueViolet,
      };

  @override
  Widget build(BuildContext context) {
    final stops = [
      for (var i = 0; i < p.etapes.length; i++)
        if (p.etapes[i].hasPosition) (i, p.etapes[i]),
    ];
    final points = stops.map((s) => LatLng(s.$2.latitude!, s.$2.longitude!)).toList();
    final markers = {
      for (final s in stops)
        Marker(
          markerId: MarkerId(s.$2.id),
          position: LatLng(s.$2.latitude!, s.$2.longitude!),
          icon: BitmapDescriptor.defaultMarkerWithHue(_hue(s.$2.statut)),
          infoWindow: InfoWindow(title: '${s.$1 + 1}. ${s.$2.libelleCible}', snippet: s.$2.statut.label),
          onTap: () => Get.to(() => EtapePage(etapeId: s.$2.id)),
        ),
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: 220,
        child: GoogleMap(
          initialCameraPosition: CameraPosition(target: points.first, zoom: 11),
          markers: markers,
          polylines: {
            if (points.length > 1)
              Polyline(
                polylineId: const PolylineId('circuit'),
                points: points,
                width: 3,
                color: ColorManager.primaryColor,
                patterns: [PatternItem.dash(18), PatternItem.gap(10)],
              ),
          },
          myLocationEnabled: true,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          mapToolbarEnabled: false,
          onMapCreated: (map) {
            if (points.length < 2) return;
            var s = points.first.latitude, n = s, w = points.first.longitude, e = w;
            for (final pt in points) {
              if (pt.latitude < s) s = pt.latitude;
              if (pt.latitude > n) n = pt.latitude;
              if (pt.longitude < w) w = pt.longitude;
              if (pt.longitude > e) e = pt.longitude;
            }
            Future.delayed(const Duration(milliseconds: 300), () {
              map.animateCamera(CameraUpdate.newLatLngBounds(
                LatLngBounds(southwest: LatLng(s, w), northeast: LatLng(n, e)),
                40,
              ));
            });
          },
        ),
      ),
    );
  }
}

class _EtapeTile extends StatelessWidget {
  const _EtapeTile({required this.etape, required this.index, required this.onTap});

  final Etape etape;
  final int index;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = etapeColor(etape.statut);
    final sub = [
      if (etape.objectif != null) Referentiels.objectifs[etape.objectif] ?? etape.objectif!,
      if (hhmm(etape.heurePrevue).isNotEmpty) 'prévu ${hhmm(etape.heurePrevue)}',
      if (etape.ville != null) etape.ville!,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: etape.statut == EtapeStatut.EN_COURS ? ColorManager.warningColor : ColorManager.dividerColor,
                width: etape.statut == EtapeStatut.EN_COURS ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                StepNumber(number: index + 1, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(etape.libelleCible, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      if (sub.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(sub, style: const TextStyle(color: ColorManager.neutralGray, fontSize: 12.5)),
                      ],
                      if (etape.motifNonRealisation == null && (etape.commentaireStatut ?? '').isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          '“${etape.commentaireStatut}”',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, fontStyle: FontStyle.italic),
                        ),
                      ] else if (etape.activites.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          '${etape.activites.length} activité${etape.activites.length > 1 ? 's' : ''}',
                          style: const TextStyle(fontSize: 12, color: ColorManager.primaryColor),
                        ),
                      ],
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    StatusChip(label: etape.statut.label, color: color),
                    if (etape.horsZone) ...[
                      const SizedBox(height: 4),
                      const StatusChip(label: 'Hors zone', color: Color(0xFFC2410C)),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomAction extends StatelessWidget {
  const _BottomAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.busy = false,
    this.color,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool busy;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
        child: SizedBox(
          height: 52,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: color ?? ColorManager.primaryColor,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: busy ? null : onPressed,
            icon: busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Icon(icon),
            label: Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({this.error, required this.onRetry});

  final String? error;
  final Future<void> Function({bool silent}) onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.event_available_outlined, size: 64, color: ColorManager.neutralGray),
            const SizedBox(height: 12),
            Text(
              error ?? "Aucune tournée publiée pour aujourd'hui.",
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            const Text(
              'Votre responsable publie le programme depuis le back-office ; il apparaît ici automatiquement.',
              textAlign: TextAlign.center,
              style: TextStyle(color: ColorManager.neutralGray),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(onPressed: () => onRetry(), icon: const Icon(Icons.refresh), label: const Text('Actualiser')),
          ],
        ),
      ),
    );
  }
}
