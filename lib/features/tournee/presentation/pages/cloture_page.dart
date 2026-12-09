import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../../core/theme/app_theme.dart';
import '../../data/tournee_models.dart';
import '../tournee_controller.dart';
import '../widgets/tournee_widgets.dart';

/// N-10: end-of-day recap and closing. Kilometres are optional: left empty,
/// the backend computes them from the GPS trail.
class CloturePage extends StatefulWidget {
  const CloturePage({super.key});

  @override
  State<CloturePage> createState() => _CloturePageState();
}

class _CloturePageState extends State<CloturePage> {
  final _remarque = TextEditingController();
  final _km = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _remarque.dispose();
    _km.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = TourneeController.to.programme.value;
    if (p == null) return const Scaffold(body: Center(child: Text('Aucune tournée.')));
    int count(EtapeStatut s) => p.etapes.where((e) => e.statut == s).length;
    final activites = p.etapes.fold<int>(0, (n, e) => n + e.activites.length);
    final encaisse = p.etapes
        .expand((e) => e.activites)
        .where((a) => a.type == TypeActivite.REGLEMENT_CLIENT)
        .fold<double>(0, (n, a) => n + (a.montant ?? 0));

    return Scaffold(
      backgroundColor: ColorManager.surfaceColor,
      appBar: AppBar(title: const Text('Clôturer la journée')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.libelle ?? 'Tournée', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                Text(jourLong(p.date), style: const TextStyle(color: ColorManager.neutralGray)),
                const SizedBox(height: 12),
                _row('Étapes terminées', '${count(EtapeStatut.TERMINEE) + count(EtapeStatut.VALIDEE)}'),
                _row('Non réalisées', '${count(EtapeStatut.NON_REALISEE)}'),
                _row('Reportées', '${count(EtapeStatut.REPORTEE)}'),
                _row('Activités saisies', '$activites'),
                if (encaisse > 0) _row('Encaissé', '${encaisse.toStringAsFixed(3)} TND'),
                if (p.demarreLe != null) _row('Démarrée à', timeOf(p.demarreLe)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            child: Column(
              children: [
                TextField(
                  controller: _km,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Kilomètres parcourus',
                    helperText: 'Laissez vide : calculés depuis le suivi GPS',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _remarque,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Remarque de fin de journée'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Après la clôture, le partage de votre position s\'arrête et la journée n\'est plus modifiable.',
            style: TextStyle(color: ColorManager.neutralGray),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: ColorManager.successColor,
            ),
            onPressed: _saving
                ? null
                : () async {
                    setState(() => _saving = true);
                    final km = double.tryParse(_km.text.replaceAll(',', '.'));
                    final closed = await TourneeController.to.cloturer(
                      remarque: _remarque.text.trim(),
                      km: km,
                    );
                    if (!mounted) return;
                    setState(() => _saving = false);
                    if (closed) Get.back<void>();
                  },
            icon: const Icon(Icons.flag),
            label: const Text('Clôturer', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
        ),
      ),
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(child: Text(label)),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      );
}
