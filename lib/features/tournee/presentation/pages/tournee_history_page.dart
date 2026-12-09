import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../data/tournee_models.dart';
import '../tournee_controller.dart';
import '../widgets/tournee_widgets.dart';

/// N-02: the last 30 days of tours.
class TourneeHistoryPage extends StatefulWidget {
  const TourneeHistoryPage({super.key});

  @override
  State<TourneeHistoryPage> createState() => _TourneeHistoryPageState();
}

class _TourneeHistoryPageState extends State<TourneeHistoryPage> {
  late Future<List<Programme>> _future = TourneeController.to.history();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ColorManager.surfaceColor,
      appBar: AppBar(title: const Text('Mes tournées')),
      body: FutureBuilder<List<Programme>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(snap.error.toString(), textAlign: TextAlign.center),
                  TextButton(
                    onPressed: () => setState(() => _future = TourneeController.to.history()),
                    child: const Text('Réessayer'),
                  ),
                ],
              ),
            );
          }
          final list = snap.data ?? const [];
          if (list.isEmpty) return const Center(child: Text('Aucune tournée sur les 30 derniers jours.'));
          return ListView.separated(
            padding: const EdgeInsets.all(14),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final p = list[i];
              final ratio = p.total == 0 ? 0.0 : p.done / p.total;
              return SectionCard(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(jourLong(p.date), style: const TextStyle(fontWeight: FontWeight.w700)),
                          if (p.libelle != null)
                            Text(p.libelle!, style: const TextStyle(color: ColorManager.neutralGray)),
                          const SizedBox(height: 6),
                          LinearProgressIndicator(
                            value: ratio,
                            minHeight: 6,
                            backgroundColor: ColorManager.surfaceColor,
                            color: ColorManager.successColor,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${p.done}/${p.total} étapes'
                            '${p.kmParcourus != null ? ' · ${p.kmParcourus!.toStringAsFixed(1)} km' : ''}',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    StatusChip(
                      label: p.statut.label,
                      color: p.statut == ProgrammeStatut.CLOTURE ? ColorManager.successColor : ColorManager.primaryColor,
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
