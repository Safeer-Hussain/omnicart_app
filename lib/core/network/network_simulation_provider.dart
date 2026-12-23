import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/app_constants.dart';

/// Reactive network fault-injection and offline simulation configuration.
class NetworkSimulationState {
  final int simulatedLatencyMs;
  final bool force503;
  final bool simulateOfflineDrop;
  final int packetDropRatePercent;
  final bool flashSaleActive;

  const NetworkSimulationState({
    this.simulatedLatencyMs = 500,
    this.force503 = false,
    this.simulateOfflineDrop = false,
    this.packetDropRatePercent = 0,
    this.flashSaleActive = false,
  });

  NetworkSimulationState copyWith({
    int? simulatedLatencyMs,
    bool? force503,
    bool? simulateOfflineDrop,
    int? packetDropRatePercent,
    bool? flashSaleActive,
  }) {
    return NetworkSimulationState(
      simulatedLatencyMs: simulatedLatencyMs ?? this.simulatedLatencyMs,
      force503: force503 ?? this.force503,
      simulateOfflineDrop: simulateOfflineDrop ?? this.simulateOfflineDrop,
      packetDropRatePercent:
          packetDropRatePercent ?? this.packetDropRatePercent,
      flashSaleActive: flashSaleActive ?? this.flashSaleActive,
    );
  }
}

/// Manages SharedPreferences-backed network simulation parameters reactively.
class NetworkSimulationNotifier extends Notifier<NetworkSimulationState> {
  @override
  NetworkSimulationState build() {
    Future.microtask(loadFromPrefs);
    return const NetworkSimulationState();
  }

  Future<void> loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    state = NetworkSimulationState(
      simulatedLatencyMs:
          prefs.getInt(AppConstants.prefSimulatedLatency) ?? 500,
      force503: prefs.getBool(AppConstants.prefForce503) ?? false,
      simulateOfflineDrop:
          prefs.getBool(AppConstants.prefSimulateOfflineDrop) ?? false,
      packetDropRatePercent:
          (prefs.getInt(AppConstants.prefPacketDropRate) ?? 0).clamp(0, 100),
      flashSaleActive:
          prefs.getBool(AppConstants.prefFlashSaleDiscount) ?? false,
    );
  }

  Future<void> setLatencyMs(int latencyMs) async {
    final clamped = latencyMs.clamp(0, 2000);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(AppConstants.prefSimulatedLatency, clamped);
    state = state.copyWith(simulatedLatencyMs: clamped);
  }

  Future<void> setForce503(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.prefForce503, enabled);
    state = state.copyWith(force503: enabled);
  }

  Future<void> setSimulateOfflineDrop(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.prefSimulateOfflineDrop, enabled);
    state = state.copyWith(simulateOfflineDrop: enabled);
  }

  Future<void> setPacketDropRate(int percent) async {
    final clamped = percent.clamp(0, 100);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(AppConstants.prefPacketDropRate, clamped);
    state = state.copyWith(packetDropRatePercent: clamped);
  }

  Future<void> setFlashSaleActive(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.prefFlashSaleDiscount, enabled);
    state = state.copyWith(flashSaleActive: enabled);
  }
}

final networkSimulationProvider =
    NotifierProvider<NetworkSimulationNotifier, NetworkSimulationState>(
      NetworkSimulationNotifier.new,
    );
