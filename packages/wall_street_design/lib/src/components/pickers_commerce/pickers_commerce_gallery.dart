import 'package:flutter/material.dart';

import '../../foundation/gallery.dart';
import '../../foundation/tokens.g.dart';
import 'commerce.dart';
import 'pickers.dart';

void _noop() {}
void _set<T>(T _) {}
void _set2<A, B>(A _, B _) {}

final _today = DateTime(2026, 11, 10);

/// Gallery entries for the 'pickers_commerce' section, in display order.
final List<WsGalleryEntry> pickersCommerceGallery = <WsGalleryEntry>[
  WsGalleryEntry(
    name: 'WsDatePicker',
    group: 'Input & control',
    summary: 'Month calendar for one date or a range, with blocked days and full keyboard support.',
    examples: [
      WsGalleryExample('Return pickup range', (_) => WsDatePicker(today: _today, range: true, start: DateTime(2026, 11, 12), end: DateTime(2026, 11, 15), onChanged: _set2, firstDate: _today, isDisabled: (d) => d.weekday == DateTime.sunday), height: 330, width: 320),
      WsGalleryExample('Single delivery date', (_) => WsDatePicker(today: _today, start: DateTime(2026, 11, 20), onChanged: _set2, firstDate: _today, lastDate: DateTime(2026, 11, 28)), height: 330, width: 320),
    ],
  ),
  WsGalleryEntry(
    name: 'WsTimePicker',
    group: 'Input & control',
    summary: 'Delivery or pickup windows as a grid; the chosen window is solid.',
    examples: [
      WsGalleryExample('Delivery windows', (_) => const WsTimePicker(label: 'Thursday, Nov 13', value: 'b', onChanged: _set, slots: [
            WsTimeSlot(id: 'a', label: '8–10 am', detail: 'Free'),
            WsTimeSlot(id: 'b', label: '10 am–12 pm', detail: 'Free'),
            WsTimeSlot(id: 'c', label: '12–2 pm', detail: r'+$2.99'),
            WsTimeSlot(id: 'd', label: '2–4 pm', detail: 'Few left'),
            WsTimeSlot(id: 'e', label: '4–6 pm', enabled: false, detail: 'Full'),
            WsTimeSlot(id: 'f', label: '6–8 pm', detail: r'+$4.99'),
          ]), height: 160),
    ],
  ),
  WsGalleryEntry(
    name: 'WsFileUpload',
    group: 'Input & control',
    summary: 'Drop zone plus attached files with progress, errors and remove.',
    examples: [
      WsGalleryExample('Support ticket photos', (_) => WsFileUpload(label: 'Photos of the damage', onBrowse: _noop, onRemove: _set, files: const [
            WsUploadFile(name: 'box-corner.jpg', sizeLabel: '2.4 MB'),
            WsUploadFile(name: 'zipper.jpg', sizeLabel: '3.1 MB', progress: 0.6),
            WsUploadFile(name: 'video-unboxing.mov', sizeLabel: '48 MB', error: 'Only photos, up to 10 MB each'),
          ]), height: 400),
    ],
  ),
  WsGalleryEntry(
    name: 'WsSlider',
    group: 'Input & control',
    summary: 'Single value and range sliders with value labels and keyboard steps.',
    examples: [
      WsGalleryExample('Single', (_) => WsSlider(label: 'Search radius', value: 25, max: 50, divisions: 10, onChanged: _set, format: (v) => '${v.round()} mi'), height: 70),
      WsGalleryExample('Range: price filter', (_) => WsRangeSlider(label: 'Price', values: const RangeValues(20, 120), max: 300, onChanged: _set, format: (v) => '\$${v.round()}'), height: 70),
    ],
  ),
  WsGalleryEntry(
    name: 'WsStarRating',
    group: 'Input & control',
    summary: 'Read-only ratings with half stars and counts, and a large input for reviews.',
    examples: [
      WsGalleryExample('Display', (_) => const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            WsStarRating(value: 4.6, count: 1284),
            SizedBox(height: WsSpace.s200),
            WsStarRating(value: 3.5, count: 42, size: 20),
          ]), height: 60),
      WsGalleryExample('Input', (_) => const WsStarRating(value: 4, onChanged: _set), height: 60),
    ],
  ),
  WsGalleryEntry(
    name: 'WsStepper',
    group: 'Input & control',
    summary: 'Whole-number quantity with round minus and plus; each end disables at its limit.',
    examples: [
      WsGalleryExample('With label', (_) => const WsStepper(label: 'Quantity', description: 'Max 10 per order', value: 2, max: 10, onChanged: _set), height: 56),
      WsGalleryExample('At minimum and maximum', (_) => const Row(children: [
            WsStepper(value: 1, min: 1, onChanged: _set, semanticLabel: 'Quantity of Linen shirt'),
            SizedBox(width: WsSpace.s800),
            WsStepper(value: 10, max: 10, onChanged: _set, semanticLabel: 'Quantity of Socks 3-pack'),
          ]), height: 56),
      WsGalleryExample('tapTargetSize: 48 grows the minus and plus hit areas', (_) => const WsStepper(label: 'Quantity', value: 3, onChanged: _set, tapTargetSize: 48), height: 56),
    ],
  ),
  WsGalleryEntry(
    name: 'WsSizeSelector',
    group: 'Commerce',
    summary: 'Clothing, men’s and women’s shoe and one-size picking with sold-out and low-stock states.',
    examples: [
      WsGalleryExample('Clothing, low stock', (_) => const WsSizeSelector(value: 'M', onChanged: _set, onSizeGuide: _noop, groups: {
            'Clothing': [WsSize('XS'), WsSize('S'), WsSize('M', left: 2), WsSize('L'), WsSize('XL', available: false), WsSize('XXL')],
          }), height: 130),
      WsGalleryExample('Shoes, Men / Women', (_) => const WsSizeSelector(value: null, onChanged: _set, onGroupChanged: _set, group: 'Men', onSizeGuide: _noop, groups: {
            'Men': [WsSize('8'), WsSize('8.5'), WsSize('9'), WsSize('9.5', available: false), WsSize('10'), WsSize('10.5'), WsSize('11'), WsSize('12')],
            'Women': [WsSize('6'), WsSize('6.5'), WsSize('7'), WsSize('7.5'), WsSize('8')],
          }, errorText: 'Choose a size to add this to your bag'), height: 240),
    ],
  ),
  WsGalleryEntry(
    name: 'WsProductCard',
    group: 'Commerce',
    summary: 'Product tile in grid, rail and list layouts; takes the product color through its morph scope.',
    examples: [
      WsGalleryExample('Grid', (_) => const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: WsProductCard(name: 'Trail runner 2', category: "Men's shoes", price: 89.99, compareAt: 119.99, designColor: Color(0xFF2F5D50), rating: 4.7, reviewCount: 1284, badge: 'Bestseller', eta: 'Arrives Thu', wished: true, onWishChanged: _set, onPressed: _noop, onAddToBag: _noop)),
            SizedBox(width: WsSpace.s300),
            Expanded(child: WsProductCard(name: 'Linen wrap dress', category: 'Women', price: 64, designColor: Color(0xFFD8B4A0), rating: 4.5, reviewCount: 312, eta: 'Arrives Fri', onWishChanged: _set, onPressed: _noop, onAddToBag: _noop)),
            SizedBox(width: WsSpace.s300),
            Expanded(child: WsProductCard(name: 'Noise cancelling headphones', category: 'Tech', price: 199, designColor: Color(0xFF1B1B1F), badge: 'New', eta: 'Arrives Thu', onWishChanged: _set, onPressed: _noop, onAddToBag: _noop)),
          ]), height: 310, width: 600),
      WsGalleryExample('Rail and list', (_) => const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            WsProductCard(variant: WsProductCardVariant.rail, name: 'Vitamin C serum', category: 'Beauty', price: 28, designColor: Color(0xFFF2A541), rating: 4.6, reviewCount: 1284, onPressed: _noop, onAddToBag: _noop),
            SizedBox(width: WsSpace.s400),
            Expanded(
              child: Column(children: [
                WsProductCard(variant: WsProductCardVariant.list, name: 'Merino crew sweater', category: 'Men', price: 78, compareAt: 98, designColor: Color(0xFF5B6C8F), eta: 'Arrives Thu', onPressed: _noop, onAddToBag: _noop),
                WsProductCard(variant: WsProductCardVariant.list, name: 'Ceramic pour-over set', category: 'Home', price: 42, designColor: Color(0xFFB5651D), eta: 'Arrives Sat', onPressed: _noop, onAddToBag: _noop),
              ]),
            ),
          ]), height: 280, width: 600),
      WsGalleryExample('Priced in euros', (_) => const Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 200,
              child: WsProductCard(name: 'Leather weekender bag', category: 'Accessories', price: 189.5, compareAt: 229, currency: 'EUR', designColor: Color(0xFF6B4F3A), rating: 4.8, reviewCount: 2140, eta: 'Arrives Mon', onWishChanged: _set, onPressed: _noop, onAddToBag: _noop),
            ),
          ), height: 310, width: 600),
      WsGalleryExample('Adding to bag: quick-add shows progress', (_) => const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 200, child: WsProductCard(name: 'Canvas high-tops', category: 'Women', price: 72, designColor: Color(0xFF3E6FB0), rating: 4.4, reviewCount: 518, eta: 'Arrives Fri', addingToBag: true, onWishChanged: _set, onPressed: _noop, onAddToBag: _noop)),
            SizedBox(width: WsSpace.s400),
            Expanded(child: WsProductCard(variant: WsProductCardVariant.list, name: 'Steel field watch', category: 'Men', price: 145, designColor: Color(0xFF4A4E57), eta: 'Arrives Thu', addingToBag: true, onPressed: _noop, onAddToBag: _noop)),
          ]), height: 310, width: 600),
    ],
  ),
  WsGalleryEntry(
    name: 'WsPrice',
    group: 'Commerce',
    summary: 'Price with optional compare-at and savings badge; reads as now / was / percent off.',
    examples: [
      WsGalleryExample('Sizes', (_) => const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            WsPrice(price: 59.99, compareAt: 79.99, size: WsPriceSize.large),
            SizedBox(height: WsSpace.s200),
            WsPrice(price: 84.99),
            SizedBox(height: WsSpace.s200),
            WsPrice(price: 18, compareAt: 24, size: WsPriceSize.small),
          ]), height: 110),
      WsGalleryExample('Currencies: USD total with code, Mexican pesos', (_) => const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            WsPrice(price: 3684.67, compareAt: 4199, showCode: true, size: WsPriceSize.large),
            SizedBox(height: WsSpace.s200),
            WsPrice(price: 1299, compareAt: 1599, currency: 'MXN'),
          ]), height: 80),
    ],
  ),
  WsGalleryEntry(
    name: 'WsTreeView',
    group: 'Navigation',
    summary: 'Expandable category tree with counts and keyboard expand and collapse.',
    examples: [
      WsGalleryExample('Categories', (_) => const WsTreeView(selectedId: 'hoodies', onSelected: _set, initiallyExpanded: {'men', 'men-clothing'}, nodes: [
            WsTreeNode(id: 'men', label: 'Men', count: 1840, children: [
              WsTreeNode(id: 'men-clothing', label: 'Clothing', count: 920, children: [
                WsTreeNode(id: 'hoodies', label: 'Hoodies', count: 112),
                WsTreeNode(id: 'tees', label: 'T-shirts', count: 240),
              ]),
              WsTreeNode(id: 'men-shoes', label: 'Shoes', count: 410, children: [WsTreeNode(id: 'running', label: 'Running', count: 96)]),
            ]),
            WsTreeNode(id: 'women', label: 'Women', count: 2210, children: [WsTreeNode(id: 'dresses', label: 'Dresses', count: 380)]),
            WsTreeNode(id: 'home', label: 'Home', count: 640, children: [WsTreeNode(id: 'kitchen', label: 'Kitchen', count: 210)]),
          ]), height: 320),
    ],
  ),
];
