import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ride_maps/ride_maps.dart';
import 'package:wall_street_design/wall_street_design.dart';

class TileClient extends Fake implements HttpClient {
  final List<int> bytes;
  final requests = <Uri>[];
  TileClient(this.bytes);
  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    requests.add(url);
    return TileRequest(bytes);
  }
}

class TileRequest extends Fake implements HttpClientRequest {
  final List<int> bytes;
  TileRequest(this.bytes);
  @override
  Future<HttpClientResponse> close() async => TileResponse(bytes);
}

class TileResponse extends Fake implements HttpClientResponse {
  final List<int> bytes;
  TileResponse(this.bytes);
  @override
  int get statusCode => 200;
  @override
  int get contentLength => bytes.length;
  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;
  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream<List<int>>.value(bytes).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
}

void main() {
  testWidgets(
    'mobile mapbox map uses mock dark style tiles, amber theme, real controls and visible attribution',
    (tester) async {
      final tile = await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawRect(
          const Rect.fromLTWH(0, 0, 256, 256),
          Paint()..color = const Color(0xff151515),
        );
        canvas.drawLine(
          const Offset(0, 30),
          const Offset(256, 180),
          Paint()
            ..color = const Color(0xff3a3a3a)
            ..strokeWidth = 6,
        );
        final image = await recorder.endRecording().toImage(256, 256);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        return data!.buffer.asUint8List();
      });
      final client = TileClient(tile!);
      debugNetworkImageHttpClientProvider = () => client;
      addTearDown(() => debugNetworkImageHttpClientProvider = null);
      const a = GeoPoint(32.7157, -117.1611);
      const b = GeoPoint(32.7313, -117.1466);
      await tester.pumpWidget(
        MaterialApp(
          theme: rideThemeData(Brightness.dark),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 390,
                height: 320,
                child: RideMap(
                  tileConfig: TileConfig.mapbox(publicToken: 'pk.mock.token'),
                  markers: const [
                    RideMarker(
                      id: 'p',
                      point: a,
                      label: 'Pickup',
                      kind: RideMarkerKind.pickup,
                    ),
                    RideMarker(
                      id: 'd',
                      point: b,
                      label: 'Destination',
                      kind: RideMarkerKind.dropoff,
                    ),
                  ],
                  route: const [a, b],
                  simulatedRoute: false,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pumpAndSettle();
      expect(client.requests, isNotEmpty);
      expect(
        client.requests.every(
          (url) =>
              url.host == 'api.mapbox.com' &&
              url.path.startsWith('/styles/v1/mapbox/dark-v11/tiles/256/') &&
              url.queryParameters['access_token'] == 'pk.mock.token',
        ),
        isTrue,
      );
      expect(find.byType(MapboxAttribution), findsOneWidget);
      expect(find.text('© Mapbox'), findsOneWidget);
      expect(find.text('© OpenStreetMap'), findsOneWidget);
      expect(find.text('Improve this map'), findsOneWidget);
      expect(find.byType(WsIconButton), findsNWidgets(3));
      expect(find.byTooltip('Pickup'), findsOneWidget);
      expect(find.byTooltip('Destination'), findsOneWidget);
      expect(find.text('SCHEMATIC MAP · NOT FOR NAVIGATION'), findsNothing);
      expect(find.textContaining('Some map tiles unavailable'), findsNothing);
      expect(
        tester.element(find.byType(RideMap)).ws.mapRoute,
        WsPrimitives.yellow400,
      );
      expect(tester.takeException(), isNull);
      // All tile reads above went through TileClient, never the real provider.
      await tester.pumpWidget(const SizedBox.shrink());
      debugNetworkImageHttpClientProvider = null;
    },
  );
  testWidgets(
    'camera and gesture frames reuse frozen tiles, requesting only final settled viewport',
    (tester) async {
      final tile = await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawColor(const Color(0xff151515), BlendMode.src);
        final picture = recorder.endRecording();
        final image = await picture.toImage(256, 256);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        picture.dispose();
        return data!.buffer.asUint8List();
      });
      final client = TileClient(tile!);
      debugNetworkImageHttpClientProvider = () => client;
      addTearDown(() => debugNetworkImageHttpClientProvider = null);
      Widget app() => MaterialApp(
        theme: rideThemeData(Brightness.dark),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 390,
              height: 320,
              child: RideMap(
                center: const GeoPoint(32.7157, -117.1611),
                initialZoom: 12,
                tileConfig: TileConfig.mapbox(publicToken: 'pk.mock.token'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(app());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();
      final initial = client.requests.length;
      expect(initial, greaterThan(0));
      await tester.pumpWidget(
        app(),
      ); // Equivalent provider value across rebuild.
      await tester.pump();
      expect(client.requests.length, initial);
      await tester.tap(find.byTooltip('Zoom in'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 140));
      expect(client.requests.length, initial);
      expect(find.textContaining('Moving map view'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 120));
      expect(client.requests.length, initial);
      await tester.pump(const Duration(milliseconds: 700));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();
      final zoomed = client.requests.length;
      expect(zoomed, greaterThan(initial));
      expect(zoomed - initial, lessThanOrEqualTo(16));
      expect(find.textContaining('Moving map view'), findsNothing);
      final center = tester.getCenter(find.byType(RideMap));
      final gesture = await tester.startGesture(center);
      await gesture.moveBy(const Offset(110, 20));
      await tester.pump(const Duration(milliseconds: 100));
      expect(client.requests.length, zoomed);
      await gesture.moveBy(const Offset(95, 30));
      await tester.pump(const Duration(milliseconds: 100));
      expect(client.requests.length, zoomed);
      await gesture.up();
      await tester.pumpAndSettle();
      final settled = client.requests.length;
      expect(settled - zoomed, lessThanOrEqualTo(16));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      debugNetworkImageHttpClientProvider = null;
    },
  );

  testWidgets(
    'full-bleed sheet drag preserves tile requests and actual credit visibility',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final tile = await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawColor(const Color(0xff151515), BlendMode.src);
        final picture = recorder.endRecording();
        final image = await picture.toImage(256, 256);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        picture.dispose();
        return data!.buffer.asUint8List();
      });
      final client = TileClient(tile!);
      debugNetworkImageHttpClientProvider = () => client;
      addTearDown(() => debugNetworkImageHttpClientProvider = null);
      const a = GeoPoint(32.7157, -117.1611);
      const b = GeoPoint(32.7489, -117.1458);
      Widget app(double sheet) => MaterialApp(
        theme: rideThemeData(Brightness.dark),
        home: Scaffold(
          body: RideMap(
            contentPadding: EdgeInsets.fromLTRB(16, 112, 16, sheet),
            controlsPadding: EdgeInsets.fromLTRB(8, 112, 8, sheet),
            tileConfig: TileConfig.mapbox(publicToken: 'pk.mock.overlay'),
            markers: const [
              RideMarker(
                id: 'p',
                point: a,
                label: 'Pickup',
                kind: RideMarkerKind.pickup,
              ),
              RideMarker(
                id: 'd',
                point: b,
                label: 'Destination',
                kind: RideMarkerKind.dropoff,
              ),
            ],
            route: const [a, b],
          ),
        ),
      );
      await tester.pumpWidget(app(180));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();
      final initial = client.requests.length;
      expect(initial, greaterThan(0));
      // At 430x932 a 256 px raster viewport intersects at most 3x5 tiles.
      expect(initial, lessThanOrEqualTo(15));
      for (final sheet in [260.0, 340.0, 420.0, 500.0]) {
        await tester.pumpWidget(app(sheet));
        await tester.pump(const Duration(milliseconds: 30));
        expect(client.requests.length, initial);
        expect(
          tester.getRect(find.byType(MapboxAttribution)).bottom,
          lessThanOrEqualTo(932 - sheet),
        );
        for (final id in ['p', 'd']) {
          final marker = tester.getRect(
            find.byKey(ValueKey('ride-marker-$id')),
          );
          expect(marker.top, greaterThanOrEqualTo(112));
          expect(marker.bottom, lessThanOrEqualTo(932 - sheet));
        }
      }
      await tester.pump(const Duration(milliseconds: 700));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();
      expect(client.requests.length - initial, lessThanOrEqualTo(15));
      expect(find.textContaining('Moving map view'), findsNothing);
      expect(
        tester.getRect(find.byType(MapboxAttribution)).bottom,
        lessThanOrEqualTo(432),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      debugNetworkImageHttpClientProvider = null;
    },
  );
}
