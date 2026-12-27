import 'dart:io';
import 'dart:ui' show Rect;

import 'package:bilisub_studio/services/window_bounds_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('WindowBounds serializes and restores valid coordinates', () {
    const original = WindowBounds(
      x: 120,
      y: 80,
      width: 1440,
      height: 900,
      maximized: true,
    );

    final restored = WindowBounds.fromJson(original.toJson());
    expect(restored, original);
    expect(restored?.toRect(), const Rect.fromLTWH(120, 80, 1440, 900));
  });

  test('WindowBounds rejects undersized, non-finite, or offscreen values', () {
    expect(
      WindowBounds.fromJson({'x': 0, 'y': 0, 'width': 800, 'height': 600}),
      isNull,
    );
    expect(
      WindowBounds.fromJson({
        'x': double.nan,
        'y': 0,
        'width': 1280,
        'height': 720,
      }),
      isNull,
    );
    expect(
      WindowBounds.fromJson({'x': 99999, 'y': 0, 'width': 1280, 'height': 720}),
      isNull,
    );
    expect(WindowBounds.fromJson('not-a-map'), isNull);
  });

  test('WindowBoundsService persists and reloads bounds from disk', () async {
    final tempDir = await Directory.systemTemp.createTemp('window_bounds_test');
    addTearDown(() async {
      if (tempDir.existsSync()) await tempDir.delete(recursive: true);
    });

    final service = WindowBoundsService(baseDir: tempDir.path);
    expect(await service.load(), isNull);

    const bounds = WindowBounds(
      x: 200,
      y: 120,
      width: 1360,
      height: 860,
      maximized: false,
    );
    await service.save(bounds);
    expect(await service.load(), bounds);
  });

  group('Multi-monitor visibility validation', () {
    const primary = Rect.fromLTWH(0, 0, 1920, 1032);
    const leftSecondary = Rect.fromLTWH(-1920, 0, 1920, 1032);

    test('keeps window fully inside primary monitor', () {
      const bounds = WindowBounds(x: 120, y: 80, width: 1440, height: 900);
      expect(isWindowBoundsVisible(bounds, const [primary]), isTrue);
      expect(clampOrNullForMonitors(bounds, const [primary]), bounds);
    });

    test('returns null when secondary monitor is disconnected', () {
      const bounds = WindowBounds(x: 2100, y: 80, width: 1280, height: 720);
      expect(isWindowBoundsVisible(bounds, const [primary]), isFalse);
      expect(clampOrNullForMonitors(bounds, const [primary]), isNull);
    });

    test('treats tiny corner overlap below threshold as invisible', () {
      const bounds = WindowBounds(x: 1850, y: 990, width: 1280, height: 720);
      // Overlap with 1920x1032 is 70x42, smaller than 120x48
      expect(isWindowBoundsVisible(bounds, const [primary]), isFalse);
      expect(clampOrNullForMonitors(bounds, const [primary]), isNull);
    });

    test('keeps window on connected left monitor with negative coordinates', () {
      const bounds = WindowBounds(x: -1700, y: 60, width: 1280, height: 720);
      expect(
        isWindowBoundsVisible(bounds, const [primary, leftSecondary]),
        isTrue,
      );
      expect(
        clampOrNullForMonitors(bounds, const [primary, leftSecondary]),
        bounds,
      );
    });

    test('skips filtering when workAreas is empty', () {
      const bounds = WindowBounds(x: 2100, y: 80, width: 1280, height: 720);
      expect(isWindowBoundsVisible(bounds, const []), isTrue);
      expect(clampOrNullForMonitors(bounds, const []), bounds);
    });

    test('queryConnectedMonitorWorkAreas returns valid rects on Windows', () {
      final areas = queryConnectedMonitorWorkAreas();
      if (Platform.isWindows) {
        expect(areas, isNotEmpty);
        for (final area in areas) {
          expect(area.width, greaterThan(0));
          expect(area.height, greaterThan(0));
        }
      }
    });

    test('normalizeMonitorWorkArea avoids origin overlap on mixed-DPI displays', () {
      final secondary = normalizeMonitorWorkArea(
        left: 1920,
        top: 0,
        right: 5760,
        bottom: 2160,
        monitorScale: 2.0,
        systemScale: 1.0,
      );
      expect(secondary, const Rect.fromLTWH(1920, 0, 1920, 1080));
    });
  });
}
