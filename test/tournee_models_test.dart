import 'package:dayco_mobile/features/tournee/data/tournee_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> json() => {
        'id': 'p1',
        'date': isoDay(DateTime.now()),
        'statut': 'EN_COURS',
        'etapes': [
          {'id': 'e2', 'ordre': 2, 'libelleCible': 'B', 'statut': 'A_FAIRE', 'latitude': '36.8', 'longitude': 10.1},
          {'id': 'e1', 'ordre': 1, 'libelleCible': 'A', 'statut': 'TERMINEE'},
        ],
      };

  test('parses a programme, sorts stops and counts progress', () {
    final p = Programme.fromJson(json());
    expect(p.etapes.map((e) => e.id), ['e1', 'e2']);
    expect(p.total, 2);
    expect(p.done, 1);
    expect(p.isToday, isTrue);
    expect(p.isOpen, isTrue);
    expect(p.etapes[1].hasPosition, isTrue);
    expect(p.etapes[1].latitude, 36.8);
  });

  test('unknown statuses fall back instead of throwing', () {
    final p = Programme.fromJson({...json(), 'statut': 'NOUVEAU'});
    expect(p.statut, ProgrammeStatut.PUBLIE);
  });

  test('round-trips through toJson for the offline cache', () {
    final p = Programme.fromJson(json());
    final again = Programme.fromJson(p.toJson());
    expect(again.etapes.length, 2);
    expect(again.statut, p.statut);
    expect(again.done, p.done);
  });

  test('replaceEtape updates one stop only', () {
    final p = Programme.fromJson(json());
    final next = p.replaceEtape(p.etapes[1].copyWith(statut: EtapeStatut.EN_COURS));
    expect(next.etapes[1].statut, EtapeStatut.EN_COURS);
    expect(next.etapes[0].statut, EtapeStatut.TERMINEE);
  });
}
