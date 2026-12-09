import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../data/tournee_models.dart';

/// Colours of a stop's status, shared by the list, the map and the sheet.
Color etapeColor(EtapeStatut s) => switch (s) {
      EtapeStatut.TERMINEE || EtapeStatut.VALIDEE => ColorManager.successColor,
      EtapeStatut.EN_COURS => ColorManager.warningColor,
      EtapeStatut.EN_ROUTE => ColorManager.primaryColor,
      EtapeStatut.NON_REALISEE => ColorManager.errorColor,
      EtapeStatut.REPORTEE => const Color(0xFFB45309),
      EtapeStatut.A_FAIRE => ColorManager.neutralGray,
    };

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class StepNumber extends StatelessWidget {
  const StepNumber({super.key, required this.number, required this.color, this.size = 30});

  final int number;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Text(
        '$number',
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.42),
      ),
    );
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.color});

  final Widget child;
  final EdgeInsets padding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ColorManager.dividerColor),
      ),
      child: child,
    );
  }
}

/// "08:30" from a backend LocalTime ("08:30:00").
String hhmm(String? t) => t == null || t.length < 5 ? '' : t.substring(0, 5);

String timeOf(DateTime? d) =>
    d == null ? '—' : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

const _mois = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
const _jours = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];

/// "mardi 9 déc." from "2026-12-09".
String jourLong(String isoDate) {
  final d = DateTime.tryParse(isoDate);
  if (d == null) return isoDate;
  return '${_jours[d.weekday - 1]} ${d.day} ${_mois[d.month - 1]}';
}
