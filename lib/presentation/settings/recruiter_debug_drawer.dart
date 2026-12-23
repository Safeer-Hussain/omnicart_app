import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../core/network/network_simulation_provider.dart';
import '../../core/theme/theme_mode_provider.dart';
import '../../core/utils/app_feedback.dart';
import '../../core/utils/stress_catalog_generator.dart';
import '../../domain/entities/stress_test_report.dart';
import '../catalog/notifiers/catalog_notifier.dart';
import 'stress_test_notifier.dart';

class RecruiterDebugDrawer extends ConsumerWidget {
  const RecruiterDebugDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final currency = ref.watch(currencyProvider);
    final themeMode = ref.watch(themeModeProvider);
    final netSim = ref.watch(networkSimulationProvider);
    final stressState = ref.watch(stressTestProvider);

    return Drawer(
      backgroundColor: colorScheme.surface,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          children: [
            Row(
              children: [
                Icon(Icons.terminal, color: colorScheme.primary, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Recruiter Debug Console',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        'Offline Architecture & Stress Tools',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Divider(color: colorScheme.outlineVariant),
            const SizedBox(height: 12),

            // Theme & Currency Toggles
            Text(
              'ENVIRONMENT CONTROLS',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.primary,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                themeMode == ThemeMode.dark
                    ? Icons.dark_mode
                    : Icons.light_mode,
                color: colorScheme.secondary,
              ),
              title: Text(
                'Obsidian / Crisp Mode',
                style: theme.textTheme.bodyMedium,
              ),
              trailing: Switch(
                value: themeMode == ThemeMode.dark,
                onChanged: (_) {
                  ref.read(themeModeProvider.notifier).toggleTheme();
                },
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                Icons.currency_exchange,
                color: colorScheme.secondary,
              ),
              title: Text(
                'Multi-Currency (${currency.code})',
                style: theme.textTheme.bodyMedium,
              ),
              trailing: OutlinedButton(
                onPressed: () {
                  ref.read(currencyProvider.notifier).toggleCurrency();
                },
                child: Text('${currency.code} (${currency.symbol.trim()})'),
              ),
            ),

            const SizedBox(height: 16),
            Divider(color: colorScheme.outlineVariant),
            const SizedBox(height: 12),

            // Network latency simulation
            Text(
              'SIMULATED NETWORK LATENCY (DIO)',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.primary,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Current latency: ${netSim.simulatedLatencyMs}ms',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            Slider(
              value: netSim.simulatedLatencyMs.toDouble(),
              min: 0,
              max: 2000,
              divisions: 20,
              activeColor: colorScheme.primary,
              label: '${netSim.simulatedLatencyMs}ms',
              onChanged: (val) {
                ref
                    .read(networkSimulationProvider.notifier)
                    .setLatencyMs(val.toInt());
              },
            ),

            const SizedBox(height: 12),
            Text(
              'Synthetic packet drop rate: ${netSim.packetDropRatePercent}%',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            Slider(
              value: netSim.packetDropRatePercent.toDouble(),
              min: 0,
              max: 100,
              divisions: 20,
              activeColor: colorScheme.error,
              label: '${netSim.packetDropRatePercent}%',
              onChanged: (val) {
                ref
                    .read(networkSimulationProvider.notifier)
                    .setPacketDropRate(val.toInt());
              },
            ),

            const SizedBox(height: 12),
            Divider(color: colorScheme.outlineVariant),
            const SizedBox(height: 12),

            // Fault Injection
            Text(
              'FAULT INJECTION & RESILIENCE',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.primary,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Simulate Offline Network Drop',
                style: theme.textTheme.bodyMedium,
              ),
              subtitle: Text(
                'Force connection drops and trigger offline SQLite catalog banner',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              value: netSim.simulateOfflineDrop,
              activeColor: colorScheme.error,
              onChanged: (val) {
                ref
                    .read(networkSimulationProvider.notifier)
                    .setSimulateOfflineDrop(val);
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Force HTTP 503 on Checkout',
                style: theme.textTheme.bodyMedium,
              ),
              subtitle: Text(
                'Simulate dark-store cluster capacity overload and retry flow',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              value: netSim.force503,
              activeColor: colorScheme.error,
              onChanged: (val) {
                ref.read(networkSimulationProvider.notifier).setForce503(val);
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Inject Flash-Sale Price Drops',
                style: theme.textTheme.bodyMedium,
              ),
              subtitle: Text(
                'Trigger instant 15% markdown flag across catalog config',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              value: netSim.flashSaleActive,
              activeColor: colorScheme.tertiary,
              onChanged: (val) {
                ref
                    .read(networkSimulationProvider.notifier)
                    .setFlashSaleActive(val);
                ref.read(catalogProvider.notifier).loadCatalog();
                AppFeedback.showInfo(
                  context,
                  val
                      ? 'Simulated flash-sale markdown active.'
                      : 'Standard pricing restored.',
                );
              },
            ),

            const SizedBox(height: 16),
            Divider(color: colorScheme.outlineVariant),
            const SizedBox(height: 12),

            // Enterprise Stress Harness (500+ SKUs)
            Text(
              'ENTERPRISE STRESS HARNESS (500+ SKUS)',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.primary,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: stressState.isRunning
                    ? null
                    : () async {
                        final report = await ref
                            .read(stressTestProvider.notifier)
                            .runStressSuite();
                        if (!context.mounted) return;
                        if (report != null && report.passed) {
                          AppFeedback.showSuccess(
                            context,
                            'Stress suite passed (${report.totalCatalogCount} SKUs).',
                          );
                        } else if (report != null) {
                          AppFeedback.showWarning(
                            context,
                            report.summaryMessage,
                          );
                        } else {
                          AppFeedback.showError(
                            context,
                            ref.read(stressTestProvider).errorMessage ??
                                'Stress suite failed.',
                          );
                        }
                      },
                icon: stressState.isRunning
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.speed, size: 18),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    stressState.isRunning
                        ? 'Running 500+ SKU Stress Test...'
                        : 'Run Stress Test (500 SKUs & Drops)',
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: stressState.isRunning
                        ? null
                        : () async {
                            final added = await ref
                                .read(stressTestProvider.notifier)
                                .injectStressSkus();
                            await ref
                                .read(catalogProvider.notifier)
                                .loadCatalog();
                            if (context.mounted && added > 0) {
                              AppFeedback.showInfo(
                                context,
                                'Seeded $added stress SKUs into catalog.',
                              );
                            }
                          },
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Seed ${StressCatalogGenerator.defaultStressSkuCount} SKUs',
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: stressState.isRunning
                        ? null
                        : () async {
                            final removed = await ref
                                .read(stressTestProvider.notifier)
                                .restoreStandardCatalog();
                            await ref
                                .read(catalogProvider.notifier)
                                .loadCatalog();
                            if (context.mounted) {
                              AppFeedback.showInfo(
                                context,
                                'Removed $removed stress SKUs.',
                              );
                            }
                          },
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Restore Catalog'),
                    ),
                  ),
                ),
              ],
            ),
            if (stressState.lastReport != null) ...[
              const SizedBox(height: 10),
              _StressReportCard(report: stressState.lastReport!),
            ],
            if (stressState.errorMessage != null) ...[
              const SizedBox(height: 8),
              Text(
                stressState.errorMessage!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],

            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colorScheme.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'BUILD & ARCHITECTURE INFO',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'App Version: ${AppConstants.appVersion}',
                    style: theme.textTheme.bodySmall,
                  ),
                  Text(
                    'Compile Target: Android SDK 36 (Android 15+)',
                    style: theme.textTheme.bodySmall,
                  ),
                  Text(
                    'State Engine: Riverpod 3.5 (NotifierProvider)',
                    style: theme.textTheme.bodySmall,
                  ),
                  Text(
                    'Local Storage: sqflite 2.4 + SharedPreferences',
                    style: theme.textTheme.bodySmall,
                  ),
                  Text(
                    'Hardware Bridge: MethodChannel & EventChannel',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StressReportCard extends StatelessWidget {
  final StressTestReport report;

  const _StressReportCard({required this.report});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final statusColor = report.passed ? colorScheme.primary : colorScheme.error;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: statusColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                report.passed ? Icons.verified : Icons.error_outline,
                size: 16,
                color: statusColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  report.passed
                      ? 'STRESS VERIFIED (${report.totalCatalogCount} SKUs)'
                      : 'STRESS CHECK FAILED',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Seed: ${report.seedDurationMs}ms | Read: ${report.queryDurationMs}ms | Sort: ${report.filterSortDurationMs}ms',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurface,
            ),
          ),
          Text(
            'Probes: ${report.networkAttempts} | Drops: ${report.networkDrops} (${report.dropRatePercent.toStringAsFixed(0)}%) | Fallbacks: ${report.offlineFallbacks}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            'Batch Queue Units: ${report.batchQueueUnitsProcessed}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
