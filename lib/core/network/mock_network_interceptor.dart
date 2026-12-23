import 'dart:math';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/datasources/local_database.dart';
import '../../domain/entities/product.dart';
import '../constants/app_constants.dart';

class MockNetworkInterceptor extends Interceptor {
  final AppDatabase database;
  final Random _random;
  final Future<List<Product>> Function()? productsLoader;

  MockNetworkInterceptor({
    required this.database,
    Random? random,
    this.productsLoader,
  }) : _random = random ?? Random();

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final customLatency = prefs.getInt(AppConstants.prefSimulatedLatency);
    final force503 = prefs.getBool(AppConstants.prefForce503) ?? false;
    final simulateOfflineDrop =
        prefs.getBool(AppConstants.prefSimulateOfflineDrop) ?? false;
    final packetDropRate = (prefs.getInt(AppConstants.prefPacketDropRate) ?? 0)
        .clamp(0, 100);

    // Configurable latency: default 400ms-850ms; 0ms skips delay for tests.
    final delayMs = customLatency ?? (400 + _random.nextInt(450));
    if (delayMs > 0) {
      await Future.delayed(Duration(milliseconds: delayMs));
    }

    // Complete synthetic offline network drop simulation.
    if (simulateOfflineDrop) {
      handler.reject(
        DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          message:
              'Synthetic offline network drop active (Stress Simulation Mode).',
        ),
      );
      return;
    }

    // Probabilistic synthetic packet drop simulation (0-100%).
    if (packetDropRate > 0 && _random.nextInt(100) < packetDropRate) {
      handler.reject(
        DioException(
          requestOptions: options,
          type: DioExceptionType.connectionTimeout,
          message:
              'Synthetic packet drop triggered ($packetDropRate% configured drop rate).',
        ),
      );
      return;
    }

    final path = options.path;

    // Check if force 503 checkout retry simulation is triggered
    if (force503 && path.contains('/api/checkout')) {
      handler.reject(
        DioException(
          requestOptions: options,
          response: Response(
            requestOptions: options,
            statusCode: 503,
            statusMessage: 'Service Unavailable - Dark-Store Cluster Overload (Recruiter Debug Mode)',
            data: {
              'error': 'Dark-Store Cluster Overload',
              'retryAfterSeconds': 5,
              'code': 'HTTP_503_STORE_CAPACITY',
            },
          ),
          type: DioExceptionType.badResponse,
        ),
      );
      return;
    }

    if (path == '/api/catalog' || path == '/api/stress/catalog') {
      final products = productsLoader != null
          ? await productsLoader!()
          : await database.getProducts();
      final data = products
          .map(
            (p) => {
              'id': p.id,
              'name': p.name,
              'price_usd': p.priceUsd,
              'stock': p.darkStoreStock,
              'upc': p.upcBarcode,
            },
          )
          .toList();

      handler.resolve(
        Response(
          requestOptions: options,
          statusCode: 200,
          data: {'status': 'ok', 'count': data.length, 'results': data},
        ),
      );
      return;
    }

    if (path == '/api/orders') {
      final orders = await database.getOrders();
      final data = orders
          .map(
            (o) => {
              'id': o.id,
              'total': o.totalUsd,
              'status': o.status.name,
              'items_count': o.items.length,
            },
          )
          .toList();

      handler.resolve(
        Response(
          requestOptions: options,
          statusCode: 200,
          data: {'status': 'ok', 'results': data},
        ),
      );
      return;
    }

    // Default pass-through
    handler.next(options);
  }
}

Dio createMockDio(
  AppDatabase database, {
  Random? random,
  Future<List<Product>> Function()? productsLoader,
}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: 'https://api.omnicart.enterprise',
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 5),
    ),
  );
  dio.interceptors.add(
    MockNetworkInterceptor(
      database: database,
      random: random,
      productsLoader: productsLoader,
    ),
  );
  return dio;
}
