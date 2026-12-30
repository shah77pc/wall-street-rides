import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../foundation/gallery.dart';
import '../../foundation/interaction.dart';
import '../../foundation/theme.dart';
import '../../foundation/tokens.g.dart';
import '../data_display/data_display_widgets.dart';
import '../feedback/progress.dart';
import '../pickers_commerce/commerce.dart';
import '../surfaces_nav/map_preview.dart';
import 'messaging.dart';
import 'tables_charts.dart';
import 'tracking.dart';

void _noop() {}

const _week = [
  WsChartPoint('Nov 4', 32),
  WsChartPoint('Nov 5', 41),
  WsChartPoint('Nov 6', 38),
  WsChartPoint('Nov 7', 47),
  WsChartPoint('Nov 8', 44),
  WsChartPoint('Nov 9', 52),
  WsChartPoint('Nov 10', 58),
];

/// Gallery entries for the 'data_tracking' section, in display order.
final List<WsGalleryEntry> dataTrackingGallery = <WsGalleryEntry>[
  WsGalleryEntry(
    name: 'WsTable',
    group: 'Data & tables',
    summary: 'Read-only table with header, zebra rows and right-aligned mono numbers.',
    examples: [
      WsGalleryExample('Order summary', (_) => const WsTable(
            columns: [WsColumn('Item', flex: 3), WsColumn('Size'), WsColumn('Qty', numeric: true), WsColumn('Price', numeric: true, flex: 2)],
            rows: [
              ['Trail runner 2', '10', 1, r'$89.99'],
              ['Merino crew sweater', 'M', 1, r'$78.00'],
              ['Socks 3-pack', 'L', 2, r'$24.00'],
            ],
          ), height: 190, width: 520),
    ],
  ),
  WsGalleryEntry(
    name: 'WsDataTable',
    group: 'Data & tables',
    summary: 'Sortable, selectable operations table with status pills, loading and pagination.',
    examples: [
      WsGalleryExample('Support console: orders', (_) => WsDataTable(
            sortColumn: 3,
            ascending: false,
            onSort: (_) {},
            selected: const {1},
            onSelect: (_, _) {},
            columns: const [WsColumn('Order', sortable: true), WsColumn('Customer', flex: 2), WsColumn('Status', flex: 2), WsColumn('Total', numeric: true, sortable: true)],
            rows: const [
              ['#WS-10482', 'Jordan Ellis', WsBadge(label: 'Out for delivery', tone: WsTone.positive), r'$184.97'],
              ['#WS-10479', 'Priya Nair', WsBadge(label: 'Overdue scan', tone: WsTone.negative), r'$64.00'],
              ['#WS-10471', 'Leo Park', WsBadge(label: 'In transit', tone: WsTone.neutral), r'$42.50'],
              ['#WS-10466', 'Ana Silva', WsBadge(label: 'Delivered', tone: WsTone.positive, icon: Icons.check_circle_rounded), r'$219.00'],
            ],
            footer: WsPagination(page: 1, pageCount: 22, onChanged: (_) {}, compact: true),
          ), height: 300, width: 640),
      WsGalleryExample('Loading', (_) => const WsDataTable(loading: true, columns: [WsColumn('Order'), WsColumn('Customer', flex: 2), WsColumn('Total', numeric: true)], rows: []), height: 230, width: 640),
    ],
  ),
  WsGalleryEntry(
    name: 'WsChart',
    group: 'Data & tables',
    summary: 'Line, bar and sparkline charts in content-primary with hover and keyboard tooltips.',
    examples: [
      WsGalleryExample('Line: orders per day', (_) => const WsChart(points: _week, semanticSummary: 'Orders per day, Nov 4 to 10, rising from 32 to 58'), height: 210, width: 560),
      WsGalleryExample('Bar: revenue per day', (_) => WsChart(points: _week, kind: WsChartKind.bar, semanticSummary: 'Revenue per day, Nov 4 to 10', format: (v) => wsMoney((v * 40).roundToDouble())), height: 210, width: 560),
      WsGalleryExample('Sparkline', (_) => const SizedBox(width: 160, child: WsChart(points: _week, kind: WsChartKind.sparkline, semanticSummary: 'Rising from 32 to 58')), height: 50),
    ],
  ),
  WsGalleryEntry(
    name: 'WsEtaPill',
    group: 'Tracking',
    summary: 'Slim one-line live ETA, monochrome; overdue adds a negative dot and "Late"; digits roll on change.',
    examples: [
      WsGalleryExample('Neutral', (_) => const Wrap(spacing: WsSpace.s300, runSpacing: WsSpace.s300, children: [
            WsEtaPill(eta: 'Thu 8 pm'),
            WsEtaPill(eta: '12 min', label: 'Arriving in'),
            WsEtaPill(eta: '2 d 4 h'),
          ]), height: 40, width: 520),
      WsGalleryExample('Compact', (_) => const Wrap(spacing: WsSpace.s300, runSpacing: WsSpace.s300, children: [
            WsEtaPill(eta: 'Thu 8 pm', compact: true),
            WsEtaPill(eta: '12 min', label: 'Arriving in', compact: true),
          ]), height: 36, width: 520),
      WsGalleryExample('Overdue', (_) => const Wrap(spacing: WsSpace.s300, runSpacing: WsSpace.s300, children: [
            WsEtaPill(eta: 'Thu 8 pm', tone: WsEtaTone.overdue),
            WsEtaPill(eta: 'Thu 8 pm', tone: WsEtaTone.overdue, compact: true),
          ]), height: 40, width: 520),
      WsGalleryExample('Inverse, over the map', (_) => const ClipRRect(
            borderRadius: BorderRadius.all(Radius.circular(WsRadius.r300)),
            child: WsMapPreview(
              child: Center(
                child: Wrap(spacing: WsSpace.s300, children: [
                  WsEtaPill(eta: '12 min', label: 'Arriving in', inverse: true),
                  WsEtaPill(eta: 'Thu 8 pm', tone: WsEtaTone.overdue, inverse: true),
                ]),
              ),
            ),
          ), height: 80, width: 520),
      WsGalleryExample('In a product scope it stays neutral', (_) => const Wrap(spacing: WsSpace.s300, children: [
            WsMorphScope(color: Color(0xFF2F5D50), child: WsEtaPill(eta: 'Thu 8 pm')),
            WsMorphScope(color: Color(0xFFE2557A), child: WsEtaPill(eta: '45 min', label: 'Arriving in')),
          ]), height: 40),
    ],
  ),
  WsGalleryEntry(
    name: 'WsEstimatedChip',
    group: 'Tracking',
    summary: 'Marks a map position as estimated, or says the parcel is waiting for a scan.',
    examples: [
      WsGalleryExample('Estimated and overdue', (_) => const Wrap(spacing: WsSpace.s300, runSpacing: WsSpace.s300, children: [WsEstimatedChip(), WsEstimatedChip(overdue: true)]), height: 50),
    ],
  ),
  WsGalleryEntry(
    name: 'WsVehicleMarker',
    group: 'Tracking',
    summary: 'Parcel marker with on-time pulse, overdue ring and delivered states, plus destination and warehouse pins.',
    examples: [
      WsGalleryExample('On the map', (_) => const ClipRRect(
            borderRadius: BorderRadius.all(Radius.circular(WsRadius.r300)),
            child: WsMapPreview(
              child: Stack(children: [
                Positioned(left: 30, top: 70, child: WsWarehousePin(label: 'Los Angeles warehouse')),
                Positioned(left: 120, top: 50, child: WsVehicleMarker()),
                Positioned(left: 220, top: 50, child: WsVehicleMarker(state: WsVehicleState.overdue)),
                Positioned(left: 320, top: 50, child: WsVehicleMarker(state: WsVehicleState.delivered)),
                Positioned(left: 395, top: 40, child: WsDestinationPin(label: 'Home')),
              ]),
            ),
          ), height: 170, width: 460),
      WsGalleryExample('Heading: east, south, west (mirrored, never upside down)', (_) => const ClipRRect(
            borderRadius: BorderRadius.all(Radius.circular(WsRadius.r300)),
            child: WsMapPreview(
              child: Stack(children: [
                Positioned(left: 40, top: 20, child: WsVehicleMarker(heading: 0)),
                Positioned(left: 160, top: 20, child: WsVehicleMarker(heading: math.pi / 2)),
                Positioned(left: 280, top: 20, child: WsVehicleMarker(heading: math.pi)),
              ]),
            ),
          ), height: 110, width: 460),
    ],
  ),
  WsGalleryEntry(
    name: 'WsTrackingCard',
    group: 'Tracking',
    summary: 'Tracking sheet header: status, headline, ETA, stages, carrier and tracking number, support.',
    examples: [
      WsGalleryExample('On time, phone width', (_) => const WsTrackingCard(
            status: 'Left the Los Angeles sort facility',
            headline: 'Arriving Thursday',
            detail: 'By 8 pm · 2 items',
            eta: 'Thu 8 pm',
            stage: 3,
            carrier: 'USPS Ground Advantage',
            trackingNumber: '9400111202026834512905',
            onMessageSupport: _noop,
            onShare: _noop,
          ), height: 330, width: 358),
      WsGalleryExample('Overdue, phone width: actions wrap, end-aligned', (_) => const WsTrackingCard(
            status: 'No scan since Phoenix, AZ yesterday 6:55 pm',
            headline: 'Running late',
            detail: 'We asked UPS for an update',
            eta: 'Thu 8 pm',
            tone: WsEtaTone.overdue,
            stage: 3,
            carrier: 'UPS Ground',
            trackingNumber: '1Z999AA10123456784',
            onMessageSupport: _noop,
          ), height: 330, width: 358),
      WsGalleryExample('Overdue with share, phone width', (_) => const WsTrackingCard(
            status: 'No scan since Phoenix, AZ yesterday 6:55 pm',
            headline: 'Running late',
            detail: 'We asked UPS for an update',
            eta: 'Thu 8 pm',
            tone: WsEtaTone.overdue,
            stage: 3,
            carrier: 'UPS Ground',
            trackingNumber: '1Z999AA10123456784',
            onMessageSupport: _noop,
            onShare: _noop,
          ), height: 330, width: 358),
    ],
  ),
  WsGalleryEntry(
    name: 'WsCheckpointTimeline',
    group: 'Tracking',
    summary: 'Carrier scans newest first, with the current, expected and overdue states.',
    examples: [
      WsGalleryExample('In transit', (_) => const WsCheckpointTimeline(checkpoints: [
            WsCheckpoint(title: 'Out for delivery', place: 'Los Angeles, CA', time: 'Expected Thu', state: WsCheckpointState.next),
            WsCheckpoint(title: 'Left the sort facility', place: 'Los Angeles, CA', time: 'Wed 6:55 pm', state: WsCheckpointState.current),
            WsCheckpoint(title: 'Arrived at sort facility', place: 'Los Angeles, CA', time: 'Wed 2:10 pm'),
            WsCheckpoint(title: 'Shipped', place: 'Commerce, CA', time: 'Tue 8:02 am'),
            WsCheckpoint(title: 'Packed', place: 'Wall Street LA warehouse', time: 'Mon 4:10 pm'),
          ]), height: 270),
      WsGalleryExample('Overdue scan', (_) => const WsCheckpointTimeline(checkpoints: [
            WsCheckpoint(title: 'Arrived at UPS hub', place: 'Phoenix, AZ', time: 'Yesterday 6:55 pm', state: WsCheckpointState.overdue),
            WsCheckpoint(title: 'Shipped', place: 'Commerce, CA', time: 'Mon 8:02 am'),
          ]), height: 124),
    ],
  ),
  WsGalleryEntry(
    name: 'WsMessageBubble',
    group: 'Messaging',
    summary: 'Support chat messages from the customer, agents and the assistant, with receipts, attachments and retry.',
    examples: [
      WsGalleryExample('Conversation', (_) => const Column(children: [
            WsMessageBubble(from: WsSender.customer, text: 'Where is my order?', time: '2:12 pm', receipt: WsReceipt.read),
            WsMessageBubble(
              from: WsSender.assistant,
              text: 'Your order left the Los Angeles sort facility at 6:55 pm and is arriving Thursday by 8 pm.',
              time: '2:12 pm',
              attachment: WsOrderAttachment(orderNumber: '#WS-10482', title: 'Trail runner 2 and 1 more', status: 'In transit · Arrives Thu', designColor: Color(0xFF2F5D50), onPressed: _noop),
            ),
            WsMessageBubble(from: WsSender.customer, text: 'Can I change the delivery address?', time: '2:13 pm', receipt: WsReceipt.sent),
            WsMessageBubble(from: WsSender.agent, name: 'Maya', text: 'Yes. I can redirect it to any US address before it goes out for delivery.', time: '2:14 pm'),
            WsMessageBubble(from: WsSender.customer, text: 'Great, use my office address.', receipt: WsReceipt.failed, onRetry: _noop),
          ]), height: 560, width: 420),
    ],
  ),
  WsGalleryEntry(
    name: 'WsTypingIndicator',
    group: 'Messaging',
    summary: 'Animated dots with "is typing"; static under reduced motion.',
    examples: [
      WsGalleryExample('Agent typing', (_) => const WsTypingIndicator(name: 'Maya'), height: 50),
    ],
  ),
];
