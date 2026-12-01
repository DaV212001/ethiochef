import 'dart:async';
import 'dart:io';

import 'package:ethiochef/services/api_client.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<T> withRealHttp<T>(Future<T> Function() body) async {
    final prev = HttpOverrides.current;
    HttpOverrides.global = null;
    try {
      return await body();
    } finally {
      HttpOverrides.global = prev;
    }
  }

  test('ApiClient deduplicates concurrent identical GETs and pools connections', () async {
    await withRealHttp(() async {
      int serverHits = 0;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        serverHits++;
        await Future.delayed(const Duration(milliseconds: 100));
        req.response.statusCode = 200;
        req.response.write('{"data":[]}');
        await req.response.close();
      });

      final client = ApiClient.forTesting();
      final uri = Uri.parse('http://127.0.0.1:${server.port}/api/categories');

      final sw = Stopwatch()..start();
      final responses = await Future.wait(
        List.generate(10, (_) => client.get(uri)),
      );
      sw.stop();

      client.close();
      await server.close(force: true);

      debugPrint(
        '[BENCH][API_CLIENT] 10 concurrent identical GETs -> serverHits=$serverHits in ${sw.elapsedMilliseconds}ms',
      );
      expect(serverHits, equals(1));
      expect(responses.every((r) => r.statusCode == 200), isTrue);
    });
  });

  test('ApiClient retries transient 503 and succeeds on 2nd attempt', () async {
    await withRealHttp(() async {
      int attempt = 0;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        attempt++;
        req.response.statusCode = attempt == 1 ? 503 : 200;
        req.response.write(attempt == 1 ? 'unavailable' : '{"ok":true}');
        await req.response.close();
      });

      final client = ApiClient.forTesting();
      final uri = Uri.parse('http://127.0.0.1:${server.port}/api/retry');
      final res = await client.get(uri, maxRetries: 2);

      client.close();
      await server.close(force: true);

      expect(attempt, equals(2));
      expect(res.statusCode, equals(200));
    });
  });

  test('ApiClient fast-fails hung socket within bounded timeout', () async {
    await withRealHttp(() async {
      final serverSocket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final accepted = <Socket>[];
      serverSocket.listen(accepted.add);

      final client = ApiClient.forTesting();
      final uri = Uri.parse('http://127.0.0.1:${serverSocket.port}/api/hung');

      bool timedOut = false;
      final sw = Stopwatch()..start();
      try {
        await client.get(
          uri,
          timeout: const Duration(milliseconds: 300),
          maxRetries: 0,
        );
      } on TimeoutException {
        timedOut = true;
      }
      sw.stop();
      expect(timedOut, isTrue);

      client.close();
      for (final s in accepted) {
        s.destroy();
      }
      await serverSocket.close();

      debugPrint(
        '[BENCH][API_CLIENT] Hung socket fast-failed in ${sw.elapsedMilliseconds}ms (offline=${client.isOffline.value})',
      );
      expect(sw.elapsedMilliseconds, lessThan(1000));
    });
  });
}
