import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../foundation/color_math.dart';
import '../../foundation/interaction.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';
import '../action/action_extras.dart';
import '../action/buttons.dart';
import '../data_display/data_display_widgets.dart';
import '../input_controls/choice_controls.dart';
import '../../motion/primitives.dart';
import 'choice_cell.dart';
import 'pickers.dart';

/// Formats money for display, the one formatter for prices and totals. Whole amounts drop the
/// cents (120 → "$120"), others keep two places, and thousands are grouped with commas.
///
/// The symbol follows [currency] (an ISO 4217 code): USD, the store's own currency, is a plain "$"
/// ("$3,684.67"), and so is a null [currency]; MXN is "MX$", CAD "CA$", AUD "A$", EUR "€12.50",
/// GBP "£9"; any other code leads with the code ("SEK 120"). [withCode] appends the code for
/// totals ("$3,684.67 USD") unless the code is already the prefix.
///
/// Zero-decimal currencies (JPY "¥1,200", KRW "₩1,200") have no sub-unit, so they round to a whole
/// amount and never show cents, even for a fractional [amount].
String wsMoney(double amount, {String? currency, bool withCode = false}) {
  // NaN and infinity have no amount to show.
  if (!amount.isFinite) return '—';
  final code = currency?.toUpperCase() ?? 'USD';
  // JPY and KRW have no sub-unit, so they round to whole units and never carry a cents place.
  final zeroDecimal = code == 'JPY' || code == 'KRW';
  final abs = amount.abs();
  final String digits;
  final bool roundedToZero;
  if (zeroDecimal) {
    // 9e15 up every double is already whole and would overflow an int, so BigInt prints it.
    final units = abs < 9e15 ? BigInt.from(abs.round()) : BigInt.from(abs);
    digits = units.toString();
    roundedToZero = units == BigInt.zero;
  } else {
    // Rounds to whole cents first, so 2.999 reads "$3" (not "$3.00") and -0.001 loses its sign.
    final cents = abs < 9e15 ? (abs * 100).round() : null;
    final whole = cents == null || cents % 100 == 0;
    digits = cents == null ? BigInt.from(abs).toString() : (whole ? '${cents ~/ 100}' : (cents / 100).toStringAsFixed(2));
    roundedToZero = cents == 0;
  }
  final parts = digits.split('.');
  final grouped = parts[0].replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
  final number = '$grouped${parts.length > 1 ? '.${parts[1]}' : ''}';
  final symbol = switch (code) {
    'USD' => r'$',
    'MXN' => r'MX$',
    'CAD' => r'CA$',
    'AUD' => r'A$',
    'EUR' => '€',
    'GBP' => '£',
    'JPY' => '¥',
    'KRW' => '₩',
    _ => '$code ',
  };
  final text = '${amount < 0 && !roundedToZero ? '-' : ''}$symbol$number';
  return withCode && symbol != '$code ' ? '$text $code' : text;
}

// On sale when [compareAt] is a real, positive price above [price] in whole cents, so 60 against
// 59.999 (both "$60") is no sale; NaN and infinite compare-at prices are ignored, and so is a
// negative price (a refund), which would otherwise read as more than 100% off.
bool _onSale(double price, double? compareAt) =>
    compareAt != null && compareAt.isFinite && compareAt > 0 && price.isFinite && price >= 0 && (compareAt * 100).roundToDouble() > (price * 100).roundToDouble();

/// Size of a [WsPrice].
enum WsPriceSize {
  /// `label-small`: product cards and rows.
  small,

  /// `label-medium`: the bag and summaries.
  medium,

  /// `heading-large`: the product sheet.
  large,
}

/// A price with an optional struck-through compare-at price and a savings badge. Screen readers hear
/// "Now $59.99, was $79.99, 25% off". The sale price stays `content-primary`; the discount is told
/// by the struck price and the accent badge, never by `negative` (that means a problem). Amounts
/// are formatted by [wsMoney] in [currency].
class WsPrice extends StatelessWidget {
  /// Creates a price.
  const WsPrice({super.key, required this.price, this.compareAt, this.size = WsPriceSize.medium, this.showSavings = true, this.currency, this.showCode = false});

  /// The price to pay, in [currency].
  final double price;

  /// The original price when on sale.
  final double? compareAt;

  /// Type size.
  final WsPriceSize size;

  /// Shows the "25% off" badge (medium and large only).
  final bool showSavings;

  /// ISO 4217 code such as "MXN"; null is USD, the store's currency. See [wsMoney].
  final String? currency;

  /// Appends the code to the price and to what screen readers hear ("$3,684.67 USD"), e.g. for
  /// totals. The struck compare-at price stays short; the code is already beside it.
  final bool showCode;

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final onSale = _onSale(price, compareAt);
    final off = onSale ? ((1 - price / compareAt!) * 100).round() : 0;
    final style = switch (size) {
      WsPriceSize.small => WsType.labelSmall,
      WsPriceSize.medium => WsType.labelMedium,
      WsPriceSize.large => WsType.headingLarge,
    };
    String money(double v, {bool code = false}) => wsMoney(v, currency: currency, withCode: code);
    return Semantics(
      container: true,
      // A saving under half a percent rounds to "0% off", so it is left unsaid (and unbadged).
      label: onSale ? 'Now ${money(price, code: showCode)}, was ${money(compareAt!, code: showCode)}${off > 0 ? ', $off% off' : ''}' : money(price, code: showCode),
      excludeSemantics: true,
      child: Wrap(spacing: WsSpace.s200, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text(money(price, code: showCode), style: style.copyWith(color: c.contentPrimary, fontFeatures: const [FontFeature.tabularFigures()])),
        if (onSale)
          Text(money(compareAt!), style: (size == WsPriceSize.large ? WsType.paragraphMedium : WsType.paragraphXsmall).copyWith(color: c.contentSecondary, decoration: TextDecoration.lineThrough, decorationColor: c.contentSecondary, fontFeatures: const [FontFeature.tabularFigures()])),
        if (onSale && off > 0 && showSavings && size != WsPriceSize.small) WsBadge(label: '$off% off', tone: WsTone.accent),
      ]),
    );
  }
}

/// One size in a [WsSizeSelector].
@immutable
class WsSize {
  /// Creates a size.
  const WsSize(this.label, {this.available = true, this.left});

  /// As printed on the tag: "M", "9.5", "One size".
  final String label;

  /// False keeps the size visible but struck through and skipped.
  final bool available;

  /// Units left when low (≤ 3 shows "Only N left in M").
  final int? left;
}

/// Size picker for clothing (XS–XXL), shoes (US men's and women's, switched with a segmented
/// control) and one-size items. Sold-out sizes stay visible, struck through, so customers see
/// the full run; low stock is called out under the grid. One Tab stop; arrows move between sizes.
class WsSizeSelector extends StatefulWidget {
  /// Creates a size selector.
  const WsSizeSelector({
    super.key,
    required this.groups,
    required this.value,
    required this.onChanged,
    this.group,
    this.onGroupChanged,
    this.onSizeGuide,
    this.errorText,
    this.label = 'Size',
    this.sizeGuideLabel = 'Size guide',
    this.groupLabel = 'Size system',
    this.unavailableLabel = 'sold out',
    this.lowStockMessage,
  });

  /// Size runs by system, e.g. {'Men': [...], 'Women': [...]}; a single entry hides the switch.
  final Map<String, List<WsSize>> groups;

  /// Selected size label.
  final String? value;

  /// Called with the chosen size label.
  final ValueChanged<String> onChanged;

  /// Visible group (defaults to the first).
  final String? group;

  /// Called when the customer switches size system.
  final ValueChanged<String>? onGroupChanged;

  /// Shows a "Size guide" link.
  final VoidCallback? onSizeGuide;

  /// "Choose a size to add this to your bag".
  final String? errorText;

  /// Heading and accessible name for the selector.
  final String label;

  /// The size chart action's label.
  final String sizeGuideLabel;

  /// Accessible name for the size system control.
  final String groupLabel;

  /// Spoken after the label of an unavailable size.
  final String unavailableLabel;

  /// Builds the low stock message from the selected size label and available units.
  final String Function(String size, int units)? lowStockMessage;

  @override
  State<WsSizeSelector> createState() => _WsSizeSelectorState();
}

class _WsSizeSelectorState extends State<WsSizeSelector> with WsRovingFocus<WsSizeSelector> {
  // The shown group: [WsSizeSelector.group] when it exists, else the first; null with no groups.
  String? get _group => widget.groups.containsKey(widget.group) ? widget.group : (widget.groups.isEmpty ? null : widget.groups.keys.first);

  List<WsSize> get _sizes => widget.groups[_group] ?? const [];

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final sizes = _sizes;
    final from = focusNodes.indexWhere((n) => n.hasFocus);
    if (from < 0) return KeyEventResult.ignored;
    // The sizes wrap freely, so up and down step like left and right.
    final next = choiceGridStep(e.logicalKey, from, sizes.length, 1, (i) => sizes[i].available, textDirection: Directionality.of(context));
    if (next == null) return KeyEventResult.ignored;
    if (next != from) {
      focusNodes[next].requestFocus();
      widget.onChanged(sizes[next].label);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ws;
    final g = _group;
    final sizes = _sizes;
    final value = widget.value;
    final error = widget.errorText;
    syncFocusNodes(sizes.length);
    final selected = sizes.indexWhere((s) => s.label == value);
    // A selected size that has since sold out can't take focus, so Tab lands on the first available one.
    syncTabStop(selected >= 0 && sizes[selected].available ? selected : sizes.indexWhere((s) => s.available));
    WsSize? low;
    for (final s in sizes) {
      if (s.label == value && s.available && s.left != null && s.left! > 0 && s.left! <= 3) low = s;
    }
    return Semantics(
      container: true,
      label: widget.label,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          // In the error state only the label and the message turn negative; the cells stay calm.
          Expanded(child: Text(value == null ? widget.label : '${widget.label}: $value', style: WsType.labelMedium.copyWith(color: error != null ? c.negative : c.contentPrimary))),
          if (widget.onSizeGuide != null) WsLink(label: widget.sizeGuideLabel, onPressed: widget.onSizeGuide, style: WsType.labelSmall),
        ]),
        if (widget.groups.length > 1 && g != null) ...[
          const SizedBox(height: WsSpace.s200),
          WsSegmentedControl<String>(
            semanticLabel: widget.groupLabel,
            value: g,
            onChanged: widget.onGroupChanged,
            segments: [for (final k in widget.groups.keys) WsSegment(value: k, label: k)],
          ),
        ],
        const SizedBox(height: WsSpace.s300),
        Focus(
          skipTraversal: true,
          onKeyEvent: _onKey,
          child: Wrap(spacing: WsSpace.s200, runSpacing: WsSpace.s200, children: [
            for (var i = 0; i < sizes.length; i++)
              WsPressable(
                button: false,
                focusNode: focusNodes[i],
                inMutuallyExclusiveGroup: true,
                checked: sizes[i].label == value,
                onPressed: sizes[i].available ? () => widget.onChanged(sizes[i].label) : null,
                semanticLabel: sizes[i].available ? sizes[i].label : '${sizes[i].label}, ${widget.unavailableLabel}',
                excludeSemantics: true,
                borderRadius: BorderRadius.circular(WsRadius.r200),
                builder: (context, st) => ChoiceCell(label: sizes[i].label, selected: sizes[i].label == value, enabled: sizes[i].available, hovered: st.active),
              ),
          ]),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: WsSpace.s200),
            child: Semantics(
              liveRegion: true,
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // Decorative: the message text carries the meaning, so the glyph is not announced.
                ExcludeSemantics(child: Icon(Icons.error_rounded, size: 16, color: c.negative)),
                const SizedBox(width: WsSpace.s100),
                Flexible(child: Text(error, style: WsType.paragraphXsmall.copyWith(color: c.negative))),
              ]),
            ),
          )
        else if (low != null)
          Padding(
            padding: const EdgeInsets.only(top: WsSpace.s200),
            // Announced like the error above: picking a low-stock size is a state change a
            // screen-reader user should hear, not only see.
            child: Semantics(
              liveRegion: true,
              child: Text(widget.lowStockMessage?.call(low.label, low.left!) ?? 'Only ${low.left} left in ${low.label}', style: WsType.paragraphXsmall.copyWith(color: c.warning)),
            ),
          ),
      ]),
    );
  }
}

/// Layout of a [WsProductCard].
enum WsProductCardVariant {
  /// Square media over text; for product grids.
  grid,

  /// Narrower, for horizontal rails.
  rail,

  /// Thumbnail beside text; for search results and the bag.
  list,
}

/// A product tile. It sits in a [WsMorphScope] of the product's [designColor], so any accent inside
/// (the list variant's Add button) takes that color; the grid's quick-add stays a neutral floating
/// button so it never disappears into the color block. Hover lifts it on desktop and reports the
/// color through [onHoverColor] so the app can morph the whole theme.
// Below this contrast ratio a product tile reads as the same surface as the page or its badge.
// No token covers this layout threshold.
const double _tileEdgeContrast = 1.5;

bool _blends(Color a, Color b) => contrastRatio(a, b) < _tileEdgeContrast;

class WsProductCard extends StatelessWidget {
  /// Creates a product card.
  const WsProductCard({
    super.key,
    required this.name,
    required this.price,
    required this.designColor,
    this.compareAt,
    this.category,
    this.rating,
    this.reviewCount,
    this.badge,
    this.eta,
    this.image,
    this.wished = false,
    this.onWishChanged,
    this.onPressed,
    this.onAddToBag,
    this.addingToBag = false,
    this.onHoverColor,
    this.variant = WsProductCardVariant.grid,
    this.width,
    this.currency,
  });

  /// Product name: "Trail runner 2".
  final String name;

  /// Price to pay, in USD.
  final double price;

  /// Original price when on sale.
  final double? compareAt;

  /// The product's design color: fills the media until a photo loads and drives the morph.
  final Color designColor;

  /// "Men's shoes".
  final String? category;

  /// Average rating, 0–5.
  final double? rating;

  /// Number of reviews behind [rating].
  final int? reviewCount;

  /// Short tag over the media: "New", "Bestseller".
  final String? badge;

  /// Delivery estimate: "Arrives Thu".
  final String? eta;

  /// Product photo; falls back to the design color.
  final Widget? image;

  /// Saved to the wishlist.
  final bool wished;

  /// Shows the wishlist heart; called with the new state.
  final ValueChanged<bool>? onWishChanged;

  /// Opens the product sheet.
  final VoidCallback? onPressed;

  /// Quick add (opens size choice when the product has sizes).
  final VoidCallback? onAddToBag;

  /// True while a quick add is in flight: the quick-add control shows a spinner, ignores presses
  /// and screen readers hear "Adding Trail runner 2 to bag". The card itself stays pressable.
  final bool addingToBag;

  /// Called with [designColor] on hover and null on exit; wire it to `WsMorphController.request`.
  final ValueChanged<Color?>? onHoverColor;

  /// Grid, rail or list layout.
  final WsProductCardVariant variant;

  /// Fixed width; grids usually pass none and let the cell size it.
  final double? width;

  /// ISO 4217 code of [price] and [compareAt], such as "EUR"; null is USD. See [wsMoney].
  final String? currency;

  @override
  Widget build(BuildContext context) {
    return WsMorphScope(color: designColor, child: Builder(builder: (context) => variant == WsProductCardVariant.list ? _list(context) : _tile(context)));
  }

  String get _semantic => [
        name,
        ?category,
        _onSale(price, compareAt)
            ? 'now ${wsMoney(price, currency: currency)}, was ${wsMoney(compareAt!, currency: currency)}'
            : wsMoney(price, currency: currency),
        // Read within 0–5 like the stars themselves, so NaN never reads "NaN stars".
        if (rating != null) '${(rating!.isNaN ? 0.0 : rating!.clamp(0.0, 5.0)).toStringAsFixed(1)} stars${reviewCount == null ? '' : ', $reviewCount reviews'}',
        ?eta,
        ?badge,
      ].join(', ');

  // A solid block of the design color stands in until the photo exists; no category icon, so it
  // never mislabels a product.
  // A design color that sits too close to the page (a black tile on the dark page) gets a
  // hairline `border-opaque` edge, so the tile and its overlays keep their shape.
  Widget _media(BuildContext context, {required double radius}) {
    final c = context.ws;
    final edge = _blends(designColor, c.backgroundPrimary);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(border: edge ? Border.all(color: c.borderOpaque) : null, borderRadius: BorderRadius.circular(radius)),
        child: ColoredBox(color: designColor, child: image == null ? const SizedBox.expand() : SizedBox.expand(child: image)),
      ),
    );
  }

  // The grid's quick-add while [addingToBag]: the same 36px floating disc in its 44px slot, holding
  // a spinner, announced as a disabled button whose label changes politely.
  Widget _addingIndicator(BuildContext context) {
    final c = context.ws;
    return Semantics(
      container: true,
      liveRegion: true,
      button: true,
      enabled: false,
      label: 'Adding $name to bag',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: wsMinTapTarget,
        child: Center(
          child: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: c.backgroundSecondary, shape: BoxShape.circle, boxShadow: context.wsShadows.s500),
            child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: c.contentPrimary)),
          ),
        ),
      ),
    );
  }

  Widget _tile(BuildContext context) {
    final c = context.ws;
    final rail = variant == WsProductCardVariant.rail;
    return SizedBox(
      width: width ?? (rail ? 156 : null),
      child: WsPressable(
        onPressed: onPressed,
        onHoverChanged: onHoverColor == null ? null : (h) => onHoverColor!(h ? designColor : null),
        semanticLabel: _semantic,
        borderRadius: BorderRadius.circular(WsRadius.r300),
        // Hover lifts the card; a press settles it to 98% as well.
        builder: (context, s) => wsPressScale(s, AnimatedSlide(
          offset: s.active && !context.wsReduceMotion ? const Offset(0, -0.015) : Offset.zero,
          duration: context.wsDuration(WsDuration.fast),
          curve: WsEasing.standard,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            AspectRatio(
              aspectRatio: rail ? 0.85 : 1,
              child: AnimatedContainer(
                duration: context.wsDuration(WsDuration.fast),
                curve: WsEasing.standard,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(WsRadius.r300), boxShadow: s.hovered ? context.wsShadows.s500 : null),
                child: Stack(fit: StackFit.expand, children: [
                  _media(context, radius: WsRadius.r300),
                  // Every overlay sits 8px from the media's edges: the badge directly, the 36px
                  // round buttons through their 44px hit areas (4px + 4px).
                  if (badge != null)
                    PositionedDirectional(
                      start: WsSpace.s200,
                      top: WsSpace.s200,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: WsSpace.s200, vertical: WsSpace.s0),
                        // The page fill reads on most tiles; on a tile of nearly the same color
                        // (black badge on a black product) switch to the raised surface.
                        decoration: BoxDecoration(
                          color: _blends(designColor, c.backgroundPrimary) ? c.backgroundTertiary : c.backgroundPrimary,
                          borderRadius: BorderRadius.circular(WsRadius.r100),
                        ),
                        child: Text(badge!, style: WsType.labelSmall.copyWith(color: c.contentPrimary)),
                      ),
                    ),
                  if (onWishChanged != null)
                    PositionedDirectional(
                      end: WsSpace.s100,
                      top: WsSpace.s100,
                      child: WsIconButton(
                        icon: Icons.favorite_border_rounded,
                        selectedIcon: Icons.favorite_rounded,
                        selected: wished,
                        semanticLabel: wished ? 'Remove $name from wishlist' : 'Add $name to wishlist',
                        kind: WsIconButtonKind.floating,
                        size: WsButtonSize.small,
                        onPressed: () => onWishChanged!(!wished),
                      ),
                    ),
                  if (onAddToBag != null)
                    PositionedDirectional(
                      end: WsSpace.s100,
                      bottom: WsSpace.s100,
                      child: addingToBag
                          ? _addingIndicator(context)
                          : WsIconButton(icon: Icons.add_rounded, semanticLabel: 'Add $name to bag', kind: WsIconButtonKind.floating, size: WsButtonSize.small, onPressed: onAddToBag),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: WsSpace.s200),
            // The card's label already reads all of this; the heart and quick-add stay reachable.
            ExcludeSemantics(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                if (category != null) Text(category!.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.labelCaps.copyWith(color: c.contentSecondary)),
                Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: WsType.labelMedium.copyWith(color: c.contentPrimary)),
                const SizedBox(height: WsSpace.s0),
                WsPrice(price: price, compareAt: compareAt, size: WsPriceSize.small, currency: currency),
                if (rating != null) ...[const SizedBox(height: WsSpace.s0), WsStarRating(value: rating!, count: reviewCount, size: 12)],
                if (eta != null)
                  Padding(
                    padding: const EdgeInsets.only(top: WsSpace.s0),
                    child: Row(children: [
                      Icon(Icons.local_shipping_rounded, size: 14, color: c.contentSecondary),
                      const SizedBox(width: WsSpace.s100),
                      Flexible(child: Text(eta!, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary))),
                    ]),
                  ),
              ]),
            ),
          ]),
        )),
      ),
    );
  }

  Widget _list(BuildContext context) {
    final c = context.ws;
    return WsPressable(
      onPressed: onPressed,
      onHoverChanged: onHoverColor == null ? null : (h) => onHoverColor!(h ? designColor : null),
      semanticLabel: _semantic,
      borderRadius: BorderRadius.circular(WsRadius.r300),
      builder: (context, s) => wsPressScale(s, AnimatedContainer(
        duration: context.wsDuration(WsDuration.fast),
        curve: WsEasing.standard,
        padding: const EdgeInsets.all(WsSpace.s200),
        decoration: BoxDecoration(color: s.active ? c.backgroundTertiary : Colors.transparent, borderRadius: BorderRadius.circular(WsRadius.r300)),
        child: Row(children: [
          SizedBox.square(dimension: 72, child: _media(context, radius: WsRadius.r200)),
          const SizedBox(width: WsSpace.s300),
          Expanded(
            child: ExcludeSemantics(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.labelMedium.copyWith(color: c.contentPrimary)),
                if (category != null) Text(category!, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary)),
                if (eta != null) Text(eta!, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary)),
              ]),
            ),
          ),
          const SizedBox(width: WsSpace.s200),
          Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
            ExcludeSemantics(child: WsPrice(price: price, compareAt: compareAt, size: WsPriceSize.small, showSavings: false, currency: currency)),
            if (onAddToBag != null) ...[
              const SizedBox(height: WsSpace.s100),
              WsButton(label: 'Add', onPressed: onAddToBag, loading: addingToBag, semanticLabel: addingToBag ? 'Adding $name to bag' : null, kind: WsButtonKind.accent, size: WsButtonSize.small, leadingIcon: Icons.add_rounded),
            ],
          ]),
        ]),
      )),
    );
  }
}

/// A node in a [WsTreeView].
@immutable
class WsTreeNode {
  /// Creates a node.
  const WsTreeNode({required this.id, required this.label, this.count, this.children = const []});

  /// Stable id reported to [WsTreeView.onSelected].
  final String id;

  /// Category name: "Hoodies".
  final String label;

  /// Items inside, e.g. products in the category.
  final int? count;

  /// Sub-categories; a node with children gets a disclosure chevron.
  final List<WsTreeNode> children;
}

/// An expandable hierarchy such as the category tree (Men > Clothing > Hoodies). Right arrow
/// expands, Left collapses (mirrored in right-to-left layouts), Enter selects.
class WsTreeView extends StatefulWidget {
  /// Creates a tree.
  const WsTreeView({super.key, required this.nodes, required this.selectedId, required this.onSelected, this.initiallyExpanded = const {}});

  /// Top-level nodes.
  final List<WsTreeNode> nodes;

  /// The selected node, shown on a `background-tertiary` row.
  final String? selectedId;

  /// Called with the id of the row picked.
  final ValueChanged<String> onSelected;

  /// Ids open on first build.
  final Set<String> initiallyExpanded;

  @override
  State<WsTreeView> createState() => _WsTreeViewState();
}

class _WsTreeViewState extends State<WsTreeView> {
  late final Set<String> _open = {...widget.initiallyExpanded};

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    void walk(List<WsTreeNode> nodes, int depth) {
      for (final n in nodes) {
        rows.add(_row(context, n, depth));
        if (_open.contains(n.id)) walk(n.children, depth + 1);
      }
    }

    walk(widget.nodes, 0);
    return Semantics(container: true, label: 'Categories', child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: rows));
  }

  Widget _row(BuildContext context, WsTreeNode n, int depth) {
    final c = context.ws;
    final hasKids = n.children.isNotEmpty;
    final open = _open.contains(n.id);
    final selected = n.id == widget.selectedId;
    void toggle(bool to) => setState(() => to ? _open.add(n.id) : _open.remove(n.id));
    // Rows indent from the start edge, so in RTL Left expands and Right collapses.
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => hasKids ? toggle(!rtl) : null,
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => hasKids ? toggle(rtl) : null,
      },
      child: WsPressable(
        onPressed: () => widget.onSelected(n.id),
        selected: selected,
        expanded: hasKids ? open : null,
        semanticLabel: [n.label, if (n.count != null) '${n.count} items', 'level ${depth + 1}'].join(', '),
        // The row's label already reads the text; only the chevron below adds its own node.
        borderRadius: BorderRadius.circular(WsRadius.r200),
        builder: (context, s) => AnimatedContainer(
          duration: context.wsDuration(WsDuration.fast),
          curve: WsEasing.standard,
          // A floor, not a fixed height, so large text scales grow the row instead of clipping it.
          constraints: const BoxConstraints(minHeight: 44),
          padding: EdgeInsetsDirectional.only(start: WsSpace.s100 + depth * WsSpace.s600, end: WsSpace.s300),
          decoration: BoxDecoration(
            color: selected ? c.backgroundTertiary : (s.active ? c.backgroundTertiary.withValues(alpha: 0.6) : Colors.transparent),
            borderRadius: BorderRadius.circular(WsRadius.r200),
          ),
          child: Row(children: [
            // The chevron toggles without selecting; its 36 by 44 target covers the whole indent cell.
            SizedBox(
              width: 36,
              height: 44,
              // Screen readers reach the same toggle here, since tapping the row selects it.
              child: hasKids
                  ? Semantics(
                      container: true,
                      button: true,
                      expanded: open,
                      label: '${open ? 'Collapse' : 'Expand'} ${n.label}',
                      onTap: () => toggle(!open),
                      child: GestureDetector(
                        excludeFromSemantics: true,
                        behavior: HitTestBehavior.opaque,
                        onTap: () => toggle(!open),
                        child: ExcludeSemantics(
                          // The chevron mirrors in RTL, so it turns the other way to point down.
                          child: AnimatedRotation(
                            turns: open ? (rtl ? -0.25 : 0.25) : 0,
                            duration: context.wsDuration(WsDuration.fast),
                            curve: WsEasing.standard,
                            child: Icon(Icons.chevron_right_rounded, size: 20, color: c.contentSecondary),
                          ),
                        ),
                      ),
                    )
                  : null,
            ),
            // One size for every row, so selecting never reflows the label; the row fill marks it.
            Expanded(child: ExcludeSemantics(child: Text(n.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: WsType.labelMedium.copyWith(color: c.contentPrimary)))),
            if (n.count != null) ...[
              const SizedBox(width: WsSpace.s200),
              ExcludeSemantics(child: Text('${n.count}', style: WsType.paragraphXsmall.copyWith(color: c.contentSecondary, fontFeatures: const [FontFeature.tabularFigures()]))),
            ],
          ]),
        ),
      ),
    );
  }
}
