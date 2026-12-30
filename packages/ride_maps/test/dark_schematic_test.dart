import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ride_maps/ride_maps.dart';
import 'package:wall_street_design/wall_street_design.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    final inter = FontLoader('packages/wall_street_design/Inter')
      ..addFont(
        rootBundle.load('packages/wall_street_design/fonts/Inter-Variable.ttf'),
      );
    await inter.load();
  });
  const pickup = GeoPoint(32.7157, -117.1611);
  const driver = GeoPoint(32.7215, -117.1611);
  const dropoff = GeoPoint(32.7313, -117.1466);
  for (final brightness in [Brightness.dark, Brightness.light]) {
    testWidgets(
      '${brightness.name} map uses Bazaar semantic theme and dense schematic',
      (tester) async {
        const boundaryKey = ValueKey('map-preview');
        await tester.pumpWidget(
          MaterialApp(
            theme: rideThemeData(brightness),
            debugShowCheckedModeBanner: false,
            home: const Scaffold(
              body: Center(
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: SizedBox(
                    width: 760,
                    height: 400,
                    child: RideMap(
                      markers: [
                        RideMarker(
                          id: 'pickup',
                          point: pickup,
                          label: 'Pickup',
                          kind: RideMarkerKind.pickup,
                        ),
                        RideMarker(
                          id: 'driver',
                          point: driver,
                          label: 'Driver',
                          kind: RideMarkerKind.driver,
                        ),
                        RideMarker(
                          id: 'dropoff',
                          point: dropoff,
                          label: 'Drop-off',
                          kind: RideMarkerKind.dropoff,
                        ),
                      ],
                      route: [
                        pickup,
                        driver,
                        GeoPoint(32.7313, -117.1611),
                        dropoff,
                      ],
                      simulatedRoute: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(RideSchematicMap), findsOneWidget);
        expect(find.byType(WsIconButton), findsNWidgets(3));
        expect(find.text('SCHEMATIC MAP · NOT FOR NAVIGATION'), findsOneWidget);
        final context = tester.element(find.byType(RideSchematicMap));
        expect(Theme.of(context).brightness, brightness);
        expect(
          context.ws.mapGround,
          brightness == Brightness.dark
              ? WsColors.dark.mapGround
              : WsColors.light.mapGround,
        );
        expect(
          context.ws.mapRoute,
          brightness == Brightness.dark
              ? WsPrimitives.yellow400
              : WsPrimitives.yellow700,
        );
        if (const bool.fromEnvironment('RIDE_MAP_CAPTURE')) {
          await tester.runAsync(() async {
            final boundary = tester.renderObject<RenderRepaintBoundary>(
              find.byKey(boundaryKey),
            );
            final image = await boundary.toImage(pixelRatio: 1.5);
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            final path = '.dart_tool/map_${brightness.name}_preview.png';
            await File(path).writeAsBytes(data!.buffer.asUint8List());
            image.dispose();
          });
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
