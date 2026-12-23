import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omni_cart_app/core/network/network_simulation_provider.dart';
import 'package:omni_cart_app/core/theme/app_theme.dart';
import 'package:omni_cart_app/presentation/navigation/adaptive_scaffold.dart';
import 'package:omni_cart_app/presentation/settings/recruiter_debug_drawer.dart';
import 'package:omni_cart_app/presentation/settings/stress_test_notifier.dart';

import '../helpers/mock_repositories.dart';

void main() {
  setUp(() {
    registerMockServices();
  });

  testWidgets(
    'Offline drop simulation shows AdaptiveScaffold banner and runs stress suite in drawer',
    (tester) async {
      tester.view.physicalSize = const Size(412, 892);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const AdaptiveScaffold(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final element = tester.element(find.byType(AdaptiveScaffold));
      final container = ProviderScope.containerOf(element);

      // Activate synthetic offline drop and verify banner renders immediately.
      await container
          .read(networkSimulationProvider.notifier)
          .setSimulateOfflineDrop(true);
      await tester.pump();
      expect(
        find.textContaining('Simulated Offline Drop Active'),
        findsOneWidget,
      );

      // Open Recruiter Debug Console drawer and run stress suite.
      final scaffoldState = tester.state<ScaffoldState>(
        find.byType(Scaffold).first,
      );
      scaffoldState.openEndDrawer();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final runButton = find.text('Run Stress Test (500 SKUs & Drops)');
      await tester.scrollUntilVisible(
        runButton,
        250,
        scrollable: find.descendant(
          of: find.byType(RecruiterDebugDrawer),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(runButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final report = container.read(stressTestProvider).lastReport;
      expect(report, isNotNull);
      expect(report!.passed, isTrue);

      await tester.scrollUntilVisible(
        find.textContaining('STRESS VERIFIED'),
        150,
        scrollable: find.descendant(
          of: find.byType(RecruiterDebugDrawer),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.textContaining('STRESS VERIFIED'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'RecruiterDebugDrawer renders cleanly without overflow on 800x360 landscape',
    (tester) async {
      tester.view.physicalSize = const Size(800, 360);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(body: RecruiterDebugDrawer()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Recruiter Debug Console'), findsOneWidget);
      final runButton = find.text('Run Stress Test (500 SKUs & Drops)');
      await tester.scrollUntilVisible(
        runButton,
        200,
        scrollable: find.byType(Scrollable),
      );
      expect(runButton, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
