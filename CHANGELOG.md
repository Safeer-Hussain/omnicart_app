# Changelog

All notable changes to the OmniCart platform are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.3+4] - 2026-12-23

### Added
- Deterministic 500+ SKU enterprise catalog generator (`StressCatalogGenerator`) producing unique product IDs, 12-digit UPC barcodes, aisle coordinates, and pricing across all 5 commerce categories.
- SQLite batch catalog upsert (`insertProductsBatch`) and safe stress-record cleanup (`deleteStressProducts`) in `AppDatabase`, wired through `CatalogRepository` and `CatalogRepositoryImpl`.
- Synthetic offline network drop (`prefSimulateOfflineDrop`) and probabilistic packet drop rate (`prefPacketDropRate`) simulation in `MockNetworkInterceptor`, plus `/api/stress/catalog` endpoint and deterministic `Random` injection.
- Reactive `NetworkSimulationNotifier` (`networkSimulationProvider`) connecting `RecruiterDebugDrawer` fault-injection controls directly to `AdaptiveScaffold`'s animated offline fallback banner.
- End-to-end `EnterpriseStressRunner` and `StressTestNotifier` executing 500+ SKU seeding, tail UPC lookup, sorting/filtering checks, 20-SKU batch queue stress, and synthetic network drop recovery while restoring prior settings.
- Unit, in-memory SQLite (`sqflite_common_ffi`), and portrait/360dp-landscape widget tests (`enterprise_stress_test.dart`, `offline_stress_drawer_test.dart`) expanding the automated test suite to 60 tests.

### Changed
- Incremented release version to `1.0.3+4` and aligned `AppConstants.appVersion` and Riverpod version metadata in `RecruiterDebugDrawer`.
- Fixed `CatalogNotifier._applyFilters` to clone the product list before sorting, preventing in-place mutation of `state.allProducts`.
- Fixed narrow portrait `AppBar` title overflow in `AdaptiveScaffold` by constraining the brand label with `Flexible` and ellipsis truncation.
- Updated `docs/AUTONOMOUS_BACKLOG.md` marking Sprint 30 complete and queuing Phase 7 (Sprints 31-35).

## [1.0.2+3] - 2026-12-08

### Added
- In-Store Self-Checkout Barcode Batch Cart Mode (`BatchScanItem`, `BatchScanRepository`, SQLite `batch_scan_queue` table) for fast physical-store queue-busting.
- Auto-queuing UPC scan pipeline and validated manual/wedge UPC entry (`submitManualUpc`) with inline error handling inside `BarcodePosNotifier`.
- Interactive `BatchScanQueueCard` UI with batch mode toggle, per-SKU quantity steppers, live batch subtotal, and atomic commit-to-cart action.
- Automatic auxiliary table migration in `AppDatabase` (`onOpen`) for `cold_chain_logs`, `exchange_rates`, and `batch_scan_queue`.
- Comprehensive unit, SQLite persistence (`sqflite_common_ffi`), and portrait/360dp-landscape widget tests (`batch_scan_repository_test.dart`, `batch_scan_queue_test.dart`).

### Changed
- Incremented release version to `1.0.2+3`.
- Updated autonomous backlog marking Sprint 29 complete (51 automated quality gate tests passing).
- Improved responsive narrow-pane safety in `BarcodePosView` using `LayoutBuilder` bounds alongside `Orientation`.

## [1.0.1+2] - 2026-11-18

### Added
- Multi-Currency Dynamic FX Engine supporting USD, EUR, GBP, and PKR.
- Local SQLite relational persistence for cached interbank exchange rates (`exchange_rates` table).
- Clean Architecture `FxRepository` with simulated live interbank rate synchronization.
- Seamless currency cycle toggle integrated into the adaptive scaffold and recruiter debug drawer.
- Unit test suite (`fx_repository_test.dart`) covering conversions, entity serialization, and state cycling.

### Changed
- Incremented build and release version to `1.0.1+2`.
- Updated autonomous backlog marking Sprint 28 complete (44 automated quality gate tests passing).

## [1.0.0+1] - 2026-11-15

### Added
- Initial release of OmniCart Enterprise Omni-Channel Fulfillment platform.
- Native POS & micro-fulfillment bridge for Android Kotlin (`MainActivity.kt`) and iOS Swift (`AppDelegate.swift`).
- MethodChannel `com.safeer.omnicart/pos_hardware` (UPC scanning, NFC tap-to-pay, thermal ESC/POS receipts).
- EventChannel `com.safeer.omnicart/inventory_telemetry` (2-second live streaming telemetry).
- Live courier route tracking using OpenStreetMap via `flutter_map` with dynamic bearing markers.
- Relational SQLite offline-first database (`sqflite`) for catalog, cart, orders, and addresses.
- On-device privacy-first AI shopping copilot and spend analytics (`fl_chart`).
- Dual theme support (Obsidian Commerce Dark and Crisp Retail Light) with zero hardcoded colors.
- 360dp landscape ergonomics with compact scrollable NavigationRail and master-detail panes.
