import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/theme/app_theme.dart';
import '../../data/tournee_models.dart';
import '../tournee_controller.dart';
import '../widgets/tournee_widgets.dart';

/// The six activity forms of the design (§C.3), one page switched on [type].
class ActiviteFormPage extends StatefulWidget {
  const ActiviteFormPage({super.key, required this.etape, required this.type});

  final Etape etape;
  final TypeActivite type;

  @override
  State<ActiviteFormPage> createState() => _ActiviteFormPageState();
}

class _ActiviteFormPageState extends State<ActiviteFormPage> {
  final _form = GlobalKey<FormState>();
  final _commentaire = TextEditingController();
  final _text = <String, TextEditingController>{};
  final _choice = <String, String?>{};
  final _photos = <XFile>[];
  int _satisfaction = 0;
  bool _saving = false;

  TextEditingController _t(String key) => _text.putIfAbsent(key, TextEditingController.new);

  @override
  void dispose() {
    _commentaire.dispose();
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  double? _num(String key) => double.tryParse(_t(key).text.replaceAll(',', '.').replaceAll(' ', ''));

  bool get _needsProof =>
      widget.type == TypeActivite.REGLEMENT_CLIENT && (_num('montant') ?? 0) > Referentiels.seuilPieceReglement;

  Map<String, dynamic> _donnees() {
    String? s(String k) => _t(k).text.trim().isEmpty ? null : _t(k).text.trim();
    final d = switch (widget.type) {
      TypeActivite.VISITE_CLIENT => {
          'objet': _choice['objet'],
          if (_satisfaction > 0) 'satisfaction': _satisfaction,
          'interlocuteur': s('interlocuteur'),
        },
      TypeActivite.COMMANDE_CLIENT => {
          'reference': s('reference'),
          'montantHT': _num('montantHT'),
          'nbLignes': _num('nbLignes')?.toInt(),
        },
      TypeActivite.REGLEMENT_CLIENT => {
          'montant': _num('montant'),
          'mode': _choice['mode'],
          'reference': s('reference'),
          'echeance': s('echeance'),
        },
      TypeActivite.LIVRAISON_CLIENT => {
          'numeroBL': s('numeroBL'),
          'receptionnaire': s('receptionnaire'),
          'reserves': s('reserves'),
        },
      TypeActivite.PROSPECTION => {
          'raisonSociale': s('raisonSociale'),
          'contact': s('contact'),
          'telephone': s('telephone'),
          'potentiel': _choice['potentiel'],
          'interet': _choice['interet'],
        },
      TypeActivite.AUTRE_REMARQUE => {
          'categorie': _choice['categorie'],
          'texte': s('texte'),
        },
    };
    d.removeWhere((_, v) => v == null);
    return d;
  }

  Future<void> _addPhoto(ImageSource source) async {
    final file = await ImagePicker().pickImage(source: source, imageQuality: 70, maxWidth: 1800);
    if (file != null) setState(() => _photos.add(file));
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    if (widget.type == TypeActivite.VISITE_CLIENT && _choice['objet'] == null) {
      Get.snackbar('Objet requis', 'Choisissez l\'objet de la visite.', snackPosition: SnackPosition.BOTTOM);
      return;
    }
    if (widget.type == TypeActivite.REGLEMENT_CLIENT && _choice['mode'] == null) {
      Get.snackbar('Mode requis', 'Choisissez le mode de règlement.', snackPosition: SnackPosition.BOTTOM);
      return;
    }
    if (_needsProof && _photos.isEmpty) {
      Get.snackbar(
        'Justificatif requis',
        'Au-delà de ${Referentiels.seuilPieceReglement.toStringAsFixed(0)} TND, joignez une photo du chèque ou du reçu.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    setState(() => _saving = true);
    await TourneeController.to.addActivite(
      widget.etape,
      type: widget.type,
      commentaire: _commentaire.text.trim().isEmpty ? null : _commentaire.text.trim(),
      donnees: _donnees(),
      pieces: _photos.map((f) => (path: f.path, type: 'PHOTO')).toList(),
    );
    if (mounted) Get.back<void>();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ColorManager.surfaceColor,
      appBar: AppBar(title: Text(widget.type.label)),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 120),
          children: [
            Text(widget.etape.libelleCible, style: const TextStyle(color: ColorManager.neutralGray)),
            const SizedBox(height: 10),
            SectionCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _fields())),
            const SizedBox(height: 12),
            SectionCard(
              child: TextFormField(
                controller: _commentaire,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Commentaire', border: InputBorder.none),
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(_needsProof ? 'Photos (justificatif obligatoire)' : 'Photos',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: _needsProof && _photos.isEmpty ? ColorManager.errorColor : null,
                          )),
                      const Spacer(),
                      IconButton(onPressed: () => _addPhoto(ImageSource.camera), icon: const Icon(Icons.photo_camera_outlined)),
                      IconButton(onPressed: () => _addPhoto(ImageSource.gallery), icon: const Icon(Icons.photo_library_outlined)),
                    ],
                  ),
                  if (_photos.isNotEmpty)
                    SizedBox(
                      height: 84,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _photos.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, i) => Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.file(File(_photos[i].path), width: 84, height: 84, fit: BoxFit.cover),
                            ),
                            Positioned(
                              right: 2,
                              top: 2,
                              child: InkWell(
                                onTap: () => setState(() => _photos.removeAt(i)),
                                child: const CircleAvatar(
                                  radius: 11,
                                  backgroundColor: Colors.black54,
                                  child: Icon(Icons.close, size: 14, color: Colors.white),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Enregistrer', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
        ),
      ),
    );
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Champ obligatoire' : null;

  String? _amount(String? v) {
    final n = double.tryParse((v ?? '').replaceAll(',', '.').replaceAll(' ', ''));
    return n == null || n <= 0 ? 'Montant invalide' : null;
  }

  Widget _input(String key, String label,
          {String? Function(String?)? validator, TextInputType? keyboard, ValueChanged<String>? onChanged}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextFormField(
          controller: _t(key),
          validator: validator,
          keyboardType: keyboard,
          onChanged: onChanged,
          decoration: InputDecoration(labelText: label),
        ),
      );

  Widget _chips(String key, String label, Map<String, String> options) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: options.entries
                  .map((o) => ChoiceChip(
                        label: Text(o.value),
                        selected: _choice[key] == o.key,
                        onSelected: (_) => setState(() => _choice[key] = o.key),
                      ))
                  .toList(),
            ),
          ],
        ),
      );

  List<Widget> _fields() {
    const money = TextInputType.numberWithOptions(decimal: true);
    return switch (widget.type) {
      TypeActivite.VISITE_CLIENT => [
          _chips('objet', 'Objet de la visite *', Referentiels.objetsVisite),
          const Text('Satisfaction du client', style: TextStyle(fontWeight: FontWeight.w600)),
          Row(
            children: List.generate(
              5,
              (i) => IconButton(
                onPressed: () => setState(() => _satisfaction = i + 1),
                icon: Icon(i < _satisfaction ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: ColorManager.tertiaryColor, size: 30),
              ),
            ),
          ),
          _input('interlocuteur', 'Interlocuteur rencontré'),
        ],
      TypeActivite.COMMANDE_CLIENT => [
          _input('reference', 'Référence / n° de commande'),
          _input('montantHT', 'Montant HT (TND)', keyboard: money),
          _input('nbLignes', 'Nombre de lignes', keyboard: TextInputType.number),
          const Text(
            'Saisissez la commande dans l\'écran Commandes ; indiquez ici sa référence.',
            style: TextStyle(color: ColorManager.neutralGray, fontSize: 12.5),
          ),
        ],
      TypeActivite.REGLEMENT_CLIENT => [
          _input('montant', 'Montant encaissé (TND) *',
              validator: _amount, keyboard: money, onChanged: (_) => setState(() {})),
          _chips('mode', 'Mode de règlement *', Referentiels.modesReglement),
          _input('reference', 'N° de chèque / traite / reçu'),
          _input('echeance', 'Échéance (jj/mm/aaaa)'),
        ],
      TypeActivite.LIVRAISON_CLIENT => [
          _input('numeroBL', 'N° de bon de livraison *', validator: _required),
          _input('receptionnaire', 'Réceptionnaire'),
          _input('reserves', 'Réserves éventuelles'),
        ],
      TypeActivite.PROSPECTION => [
          _input('raisonSociale', 'Raison sociale *', validator: _required),
          _input('contact', 'Contact'),
          _input('telephone', 'Téléphone', keyboard: TextInputType.phone),
          _chips('potentiel', 'Potentiel', Referentiels.potentiels),
          _chips('interet', 'Intérêt', Referentiels.interets),
        ],
      TypeActivite.AUTRE_REMARQUE => [
          _chips('categorie', 'Catégorie', Referentiels.categoriesRemarque),
          _input('texte', 'Remarque *', validator: (v) => _commentaire.text.trim().isEmpty ? _required(v) : null),
        ],
    };
  }
}
