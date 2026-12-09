import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../../core/theme/app_theme.dart';
import '../../data/tournee_models.dart';
import '../pages/tournee_today_page.dart';
import '../tournee_controller.dart';

/// Compact card on the home map: today's tour at a glance, tap to open it.
/// Hidden when there is no programme for today.
class TourneeBanner extends StatelessWidget {
  const TourneeBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final c = TourneeController.to;
    return Obx(() {
      final p = c.programme.value;
      if (p == null || !p.isToday || p.statut == ProgrammeStatut.ANNULE) return const SizedBox.shrink();
      final next = p.etapes.where((e) => !e.statut.isDone).firstOrNull;
      final subtitle = switch (p.statut) {
        ProgrammeStatut.PUBLIE => '${p.total} étape${p.total > 1 ? 's' : ''} · à démarrer',
        ProgrammeStatut.CLOTURE => 'Journée clôturée · ${p.done}/${p.total}',
        _ => next == null ? 'Toutes les étapes sont traitées' : 'Prochaine : ${next.libelleCible}',
      };
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Material(
          color: Colors.white,
          elevation: 4,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => Get.to(() => const TourneeTodayPage()),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: ColorManager.primaryColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.route, color: ColorManager.primaryColor, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Tournée du jour · ${p.done}/${p.total}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: ColorManager.neutralGray, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  if (c.tracking.value)
                    const Padding(
                      padding: EdgeInsets.only(right: 6),
                      child: Icon(Icons.my_location, size: 16, color: ColorManager.successColor),
                    ),
                  const Icon(Icons.chevron_right, color: ColorManager.neutralGray),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }
}
