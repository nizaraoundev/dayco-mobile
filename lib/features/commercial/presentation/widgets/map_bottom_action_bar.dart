import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import 'client_palette.dart';

/// The clients / stock / add row that floats at the bottom of the map.
///
/// Pulled out of the map page so it can be laid out at any width in a test:
/// three controls carrying labels do not fit across a small phone, and the
/// only way to know where they stop fitting is to render them and look.
///
/// It takes plain values and callbacks rather than the map controller, so a
/// test needs no GetX, no network and no platform map view.
///
/// Sizing is decided by the width it is given, not by the device:
///
/// * under [compactWidth] the pills keep their icon and drop their word. An
///   ellipsis was tried first and produced "St..." under a red overflow
///   stripe — a bug with rounded corners, not a responsive layout.
/// * from [tabletWidth] up, everything gains padding and a point of type
///   rather than floating as phone-sized controls in a wide bar.
/// * the add menu's labels are capped against the width actually available,
///   because an open menu used to widen the row past the screen edge.
class MapBottomActionBar extends StatelessWidget {
  const MapBottomActionBar({
    super.key,
    required this.clientsLabel,
    required this.clientsCount,
    required this.onOpenClients,
    required this.onOpenStock,
    required this.addMenuOpen,
    required this.onToggleAddMenu,
    required this.onSelectKind,
    this.stockLabel = 'Stock',
  });

  /// Below this the pills show their icon alone.
  ///
  /// Measured, not guessed: "Liste des clients" with its count badge needs
  /// about 236 px, "Stock" about 105, and the add button 54, which with the
  /// gaps and the page margins wants a ~450 px screen. Nearly every phone is
  /// narrower than that, so on a phone the words were never going to fit —
  /// letting them try is what produced "Liste …" and "St…" under a red
  /// overflow stripe.
  static const double compactWidth = 460;
  static const double tabletWidth = 600;

  /// Floors taken from a laid-out bar, not from arithmetic on paper: the
  /// earlier attempts at this all overflowed because the numbers were
  /// guessed. Measured at a text scale of 1: clients in icon form with a
  /// three-digit badge comes to 108 — 28 of padding, a 20 icon, 7 of gap and
  /// a badge that carries 16 of its own padding, which is what the guesses
  /// kept leaving out. Stock comes to 46. The headroom covers four digits.
  static const double _compactClientsPillWidth = 112;
  static const double _compactStockPillWidth = 46;

  /// The same two pills carrying their words.
  static const double _labelledClientsPillWidth = 236;
  static const double _labelledStockPillWidth = 105;

  /// Under this an entry's label is a stump, so the menu shows circles only.
  static const double _minDialLabelWidth = 64;

  final String clientsLabel;
  final int clientsCount;
  final VoidCallback onOpenClients;
  final VoidCallback onOpenStock;
  final String stockLabel;

  final bool addMenuOpen;
  final VoidCallback onToggleAddMenu;
  final ValueChanged<ClientKind> onSelectKind;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final tablet = width >= tabletWidth;

        // An open menu is the widest this row ever gets: each entry adds a
        // label and a circle beside the pills. Below tablet width there is
        // not room for that *and* two worded pills, so opening the menu puts
        // the pills into their icon form for as long as it is open. Guessing
        // instead of measuring is what let the row overflow twice.
        final compact = width < compactWidth || (addMenuOpen && !tablet);
        final gap = compact ? 8.0 : 10.0;
        final dialDiameter = compact ? 42.0 : (tablet ? 52.0 : 46.0);

        // What the pills cannot give up.
        final pillsFloor = compact
            ? _compactClientsPillWidth + _compactStockPillWidth
            : _labelledClientsPillWidth + _labelledStockPillWidth;

        // Everything left for an entry's label, once the pills, the gaps,
        // the circle and the space beside it are paid for.
        final labelRoom = width - pillsFloor - 2 * gap - dialDiameter - 10;
        final showDialLabels = labelRoom >= _minDialLabelWidth;

        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // Only this one flexes. Two flexible pills split the leftover
            // evenly — 72 px each — which wasted 26 on stock, that needs 46,
            // while starving clients, that needs 92. Stock takes its natural
            // width and clients absorbs whatever is left.
            Flexible(child: _clientsPill(compact: compact, tablet: tablet)),
            SizedBox(width: gap),
            _stockPill(compact: compact, tablet: tablet),
            SizedBox(width: gap),
            // Deliberately not Flexible. Three flexible children get an
            // equal share of the row whatever they need, which handed the
            // dial 90 px it had no use for and left the clients pill 2 px
            // short — the overflow this bar kept coming back with. Rigid,
            // it takes only the width its capped label allows, and the two
            // pills divide the rest.
            AddClientSpeedDial(
              open: addMenuOpen,
              showLabels: showDialLabels,
              maxLabelWidth: showDialLabels
                  ? labelRoom.clamp(_minDialLabelWidth, 220.0).toDouble()
                  : 0,
              compact: compact,
              tablet: tablet,
              onToggle: onToggleAddMenu,
              onSelect: onSelectKind,
            ),
          ],
        );
      },
    );
  }

  Widget _clientsPill({required bool compact, required bool tablet}) {
    return Material(
      color: ColorManager.primaryColor,
      borderRadius: BorderRadius.circular(28),
      elevation: 5,
      shadowColor: ColorManager.primaryColor.withOpacity(0.4),
      child: InkWell(
        onTap: onOpenClients,
        borderRadius: BorderRadius.circular(28),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 14 : (tablet ? 24 : 20),
            vertical: tablet ? 15 : 13,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.groups_outlined,
                color: Colors.white,
                size: tablet ? 22 : 20,
              ),
              if (!compact) ...[
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    clientsLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    softWrap: false,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: tablet ? 16 : 15,
                    ),
                  ),
                ),
              ],
              if (clientsCount > 0)
                Padding(
                  padding: EdgeInsets.only(left: compact ? 7 : 10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.22),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$clientsCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stockPill({required bool compact, required bool tablet}) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(28),
      elevation: 5,
      shadowColor: ColorManager.shadowColor,
      child: InkWell(
        onTap: onOpenStock,
        borderRadius: BorderRadius.circular(28),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 13 : (tablet ? 20 : 16),
            vertical: tablet ? 15 : 13,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.inventory_2_outlined,
                color: const Color(0xFF7C3AED),
                size: tablet ? 22 : 20,
              ),
              if (!compact) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    stockLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    softWrap: false,
                    style: TextStyle(
                      color: const Color(0xFF3A2B5C),
                      fontWeight: FontWeight.w700,
                      fontSize: tablet ? 16 : 15,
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

/// The one way to start a new record, sitting next to the clients list.
///
/// The kind is picked before the form opens rather than inside it, so the
/// colour, the fields and the eventual map pin are settled from the first tap.
class AddClientSpeedDial extends StatefulWidget {
  const AddClientSpeedDial({
    super.key,
    required this.open,
    required this.onToggle,
    required this.onSelect,
    required this.maxLabelWidth,
    this.showLabels = true,
    this.compact = false,
    this.tablet = false,
  });

  final bool open;
  final VoidCallback onToggle;
  final ValueChanged<ClientKind> onSelect;

  /// False when the row has no room left for words: the entries then show
  /// their coloured circles alone, which still tell the three kinds apart.
  final bool showLabels;

  /// Ceiling for an open entry's label, worked out from the room the row has.
  /// Without it a long label widens the row and pushes it off the screen.
  final double maxLabelWidth;

  final bool compact;
  final bool tablet;

  @override
  State<AddClientSpeedDial> createState() => _AddClientSpeedDialState();
}

class _AddClientSpeedDialState extends State<AddClientSpeedDial>
    with SingleTickerProviderStateMixin {
  // Bottom-up: the first entry sits closest to the button.
  static const List<ClientKind> _kinds = [
    ClientKind.prospect,
    ClientKind.subClient,
    ClientKind.b2b,
  ];

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    reverseDuration: const Duration(milliseconds: 200),
    value: widget.open ? 1 : 0,
  );

  @override
  void didUpdateWidget(AddClientSpeedDial oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open != oldWidget.open) {
      widget.open ? _controller.forward() : _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            // Fully closed: take no space at all, so the collapsed dial never
            // swallows taps meant for the map.
            if (_controller.value == 0) return const SizedBox.shrink();

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = _kinds.length - 1; i >= 0; i--)
                  _buildOption(_kinds[i], i),
                const SizedBox(height: 12),
              ],
            );
          },
        ),
        _buildMainButton(),
      ],
    );
  }

  Widget _buildOption(ClientKind kind, int index) {
    // Staggered so the entries unfurl outward from the button.
    final start = 0.08 * index;
    final animation = CurvedAnimation(
      parent: _controller,
      curve: Interval(start, (start + 0.7).clamp(0.0, 1.0)),
    );
    final value = animation.value;
    final color = ClientPalette.forKind(kind);
    final diameter = widget.compact ? 42.0 : (widget.tablet ? 52.0 : 46.0);

    return Opacity(
      opacity: value.clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(0, (1 - value) * 18),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Capped against the room the row actually has: an unbounded
              // label widens the row and pushes it off the screen while the
              // menu is open, which is exactly how this overflowed before.
              if (widget.showLabels) ...[
                Flexible(
                  child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: widget.maxLabelWidth),
                  child: Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    elevation: 3,
                    shadowColor: ColorManager.shadowColor,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      child: Text(
                        ClientPalette.label(kind),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        softWrap: false,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                elevation: 5,
                shadowColor: color.withOpacity(0.5),
                child: Ink(
                  decoration: BoxDecoration(
                    gradient: ClientPalette.gradient(color),
                    shape: BoxShape.circle,
                  ),
                  child: InkWell(
                    onTap: () => widget.onSelect(kind),
                    customBorder: const CircleBorder(),
                    child: SizedBox(
                      width: diameter,
                      height: diameter,
                      child: Icon(
                        ClientPalette.icon(kind),
                        color: Colors.white,
                        size: widget.compact ? 19 : (widget.tablet ? 24 : 21),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMainButton() {
    // Never under 48 dp: that is the smallest comfortable tap target, and this
    // is the button every registration starts from.
    final diameter = widget.compact ? 50.0 : (widget.tablet ? 62.0 : 54.0);

    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      elevation: 6,
      shadowColor: ColorManager.primaryColor.withOpacity(0.5),
      child: Ink(
        decoration: BoxDecoration(
          gradient: ClientPalette.gradient(ColorManager.primaryColor),
          shape: BoxShape.circle,
        ),
        child: InkWell(
          onTap: widget.onToggle,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: diameter,
            height: diameter,
            child: RotationTransition(
              // 45 degrees turns the plus into a close.
              turns: Tween<double>(begin: 0, end: 0.125).animate(_controller),
              child: Icon(
                Icons.add,
                color: Colors.white,
                size: widget.compact ? 26 : (widget.tablet ? 32 : 28),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
