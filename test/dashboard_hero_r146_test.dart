import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/dashboard/dashboard_charts.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_rates_service.dart';
import 'test_channel_mocks.dart';

/// The bigger hero, smooth chart and card gradients (R-146): the
/// hero has more padding and a larger balance figure, the net-worth
/// sparkline is a smooth Catmull-Rom curve with a gradient fill, and
/// the hero + dashboard cards carry subtle Ocean Blue gradients.
void main() {
  group('smoothCurveSegments', () {
    Offset at(double x, double y) => Offset(x, y);

    /// The point on one cubic Bezier segment at t.
    Offset bezier(SmoothCurveSegment s, double t) {
      final u = 1 - t;
      return Offset(
        u * u * u * s.start.dx +
            3 * u * u * t * s.control1.dx +
            3 * u * t * t * s.control2.dx +
            t * t * t * s.end.dx,
        u * u * u * s.start.dy +
            3 * u * u * t * s.control1.dy +
            3 * u * t * t * s.control2.dy +
            t * t * t * s.end.dy,
      );
    }

    test('fewer than two points give no segments', () {
      expect(smoothCurveSegments([]), isEmpty);
      expect(smoothCurveSegments([at(0, 0)]), isEmpty);
    });

    test('two points give one straight segment', () {
      final segments = smoothCurveSegments([at(0, 0), at(10, 10)]);
      expect(segments, hasLength(1));
      expect(segments.first.start, at(0, 0));
      expect(segments.first.end, at(10, 10));
    });

    test('the curve passes through every input point', () {
      final points = [at(0, 0), at(10, 10), at(20, 0), at(30, 10)];
      final segments = smoothCurveSegments(points);
      expect(segments, hasLength(points.length - 1));
      for (var i = 0; i < segments.length; i++) {
        expect(segments[i].start, points[i]);
        expect(segments[i].end, points[i + 1]);
      }
    });

    test('a peak bends the curve off the straight line', () {
      final segments = smoothCurveSegments(
        [at(0, 0), at(10, 10), at(20, 0), at(30, 10)],
      );
      // The midpoint of the first segment sits above the chord
      // midpoint (5, 5): the curve bends toward the peak.
      final mid = bezier(segments.first, 0.5);
      expect(mid.dy, greaterThan(5.5));
    });

    test('flat data stays flat: no wobble on a straight line', () {
      final segments = smoothCurveSegments(
        [at(0, 0), at(10, 0), at(20, 0), at(30, 0)],
      );
      for (final segment in segments) {
        expect(bezier(segment, 0.5).dy, closeTo(0.0, 0.001));
      }
    });

    test('identical points do not produce NaN control points', () {
      final segments = smoothCurveSegments(
        [at(5, 5), at(5, 5), at(5, 5)],
      );
      for (final segment in segments) {
        for (final point in [
          segment.start,
          segment.control1,
          segment.control2,
          segment.end,
        ]) {
          expect(point.dx.isFinite, isTrue);
          expect(point.dy.isFinite, isTrue);
        }
      }
    });
  });

  group('heroGradient', () {
    test('starts at the hero fill and stays deep navy', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        final gradient = heroGradient(scheme);
        expect(gradient.colors.first, scheme.heroFill);
        // The lightest stop still keeps white on-hero ink above the
        // 4.5:1 text bar, so the D-159 contrast pair holds across
        // the whole hero.
        expect(
          meetsTextContrast(scheme.onHero, gradient.colors.last),
          isTrue,
        );
      }
    });
  });

  group('cardGradient', () {
    test('runs between the card surface and the next surface step', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        final gradient = cardGradient(scheme);
        expect(gradient.colors.first, scheme.cardSurface);
        expect(gradient.colors.last, scheme.surfaceContainerLow);
      }
    });
  });

  Future<void> pumpComponent(
    WidgetTester tester,
    Widget child, {
    Brightness brightness = Brightness.light,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: brightness == Brightness.light
            ? LocketTheme.lightTheme
            : LocketTheme.darkTheme,
        darkTheme: LocketTheme.darkTheme,
        themeMode: brightness == Brightness.light
            ? ThemeMode.light
            : ThemeMode.dark,
        home: Scaffold(body: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  BoxDecoration inkDecoration(WidgetTester tester) {
    final ink = tester.widget<Ink>(find.byType(Ink));
    return ink.decoration as BoxDecoration;
  }

  testWidgets('the hero paints a gradient, not a flat fill',
      (tester) async {
    await pumpComponent(
      tester,
      const LocketGradientHero(child: Text('hero')),
    );
    final decoration = inkDecoration(tester);
    expect(decoration.gradient, isA<LinearGradient>());
    expect(
      (decoration.gradient as LinearGradient).colors.first,
      LocketColorScheme.light.heroFill,
    );
  });

  testWidgets('a gradient card paints a gradient; the default stays flat',
      (tester) async {
    await pumpComponent(
      tester,
      const LocketCard(
        key: ValueKey('card'),
        gradient: true,
        child: Text('card'),
      ),
    );
    expect(inkDecoration(tester).gradient, isA<LinearGradient>());

    await pumpComponent(
      tester,
      const LocketCard(key: ValueKey('card'), child: Text('card')),
    );
    expect(find.byType(Ink), findsNothing);
    final material = tester.widget<Material>(
      find.descendant(
        of: find.byKey(const ValueKey('card')),
        matching: find.byType(Material),
      ),
    );
    expect(material.color, LocketColorScheme.light.cardSurface);
  });

  group('dashboard hero', () {
    Future<void> pumpDashboard(WidgetTester tester) async {
      mockSecureStorageChannel();
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(400, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(
            body: DashboardPage(
              locale: 'en',
              onNavigate: (_) {},
              ratesService: offlineRatesService(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the hero has bigger padding and a larger figure',
        (tester) async {
      await pumpDashboard(tester);

      final hero = tester.widget<LocketGradientHero>(
        find.byType(LocketGradientHero),
      );
      expect(hero.padding, const EdgeInsets.all(LocketSpacing.xxl));
      final figure = tester.widget<Text>(
        find.descendant(
          of: find.byType(LocketGradientHero),
          matching: find.text('0 Toman'),
        ),
      );
      expect(figure.style?.fontSize, 56.0);
    });

    testWidgets('the sparkline is taller', (tester) async {
      mockSecureStorageChannel();
      SharedPreferences.setMockInitialValues({
        'net_worth_snapshots': jsonEncode([
          {
            'dayMillis': 0,
            'totalToman': 1000000,
            'banksToman': 1000000,
            'assetsToman': 0,
          },
          {
            'dayMillis': 86400000,
            'totalToman': 1200000,
            'banksToman': 1200000,
            'assetsToman': 0,
          },
          {
            'dayMillis': 172800000,
            'totalToman': 1100000,
            'banksToman': 1100000,
            'assetsToman': 0,
          },
        ]),
      });
      tester.view.physicalSize = const Size(400, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(
            body: DashboardPage(
              locale: 'en',
              onNavigate: (_) {},
              ratesService: offlineRatesService(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final sparkline = find.byType(NetWorthSparkline);
      expect(sparkline, findsOneWidget);
      expect(tester.getSize(sparkline).height, 64.0);
    });
  });
}
