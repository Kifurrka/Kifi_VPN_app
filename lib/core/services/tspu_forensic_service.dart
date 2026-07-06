import 'dart:async';
import 'dart:io';

import 'package:vless_vpn_app/domain/entities/tspu_audit_result.dart';
import 'package:vless_vpn_app/domain/entities/tspu_audit_settings.dart';

/// Runs sequential low-level socket/HTTP probes to detect TSPU filtering.
class TspuForensicService {
  const TspuForensicService();

  Stream<TspuAuditEvent> runAudit(TspuAuditSettings settings) async* {
    final logs = <String>[];
    final results = <TspuTestResult>[];
    TspuTestResult? test1;
    TspuTestResult? test2;

    void log(String line) {
      logs.add(line);
    }

    TspuAuditEvent emitLog(String line) {
      log(line);
      return TspuAuditLogEvent(line);
    }

    yield emitLog('[INFO] Platform: ${Platform.operatingSystem}');
    yield emitLog('[INFO] Timeout: ${settings.timeout.inSeconds}s per probe');

    // ── Test 1: System DNS ──────────────────────────────────────────────
    yield TspuAuditTestStarted(1);
    test1 = await _runTest1(settings, log);
    results.add(test1);
    yield TspuAuditTestFinished(test1);

    // ── Test 2: Direct DNS transport ────────────────────────────────────
    yield TspuAuditTestStarted(2);
    test2 = await _runTest2(settings, log);
    results.add(test2);
    yield TspuAuditTestFinished(test2);

    // ── Test 3: Whitelist perimeter ─────────────────────────────────────
    yield TspuAuditTestStarted(3);
    final test3 = await _runTest3(settings, test1, test2, log);
    results.add(test3);
    yield TspuAuditTestFinished(test3);

    // ── Test 4: RuVDS ASN block ─────────────────────────────────────────
    yield TspuAuditTestStarted(4);
    final test4 = await _runTest4(settings, log);
    results.add(test4);
    yield TspuAuditTestFinished(test4);

    // ── Test 5: IP-to-SNI matching ──────────────────────────────────────
    yield TspuAuditTestStarted(5);
    final test5 = await _runTest5(settings, log);
    results.add(test5);
    yield TspuAuditTestFinished(test5);

    // ── Test 6: Port filtering ──────────────────────────────────────────
    yield TspuAuditTestStarted(6);
    final test6 = await _runTest6(settings, log);
    results.add(test6);
    yield TspuAuditTestFinished(test6);

    // ── Test 7: Domain fronting / balancer ──────────────────────────────
    yield TspuAuditTestStarted(7);
    final test7 = await _runTest7(settings, log);
    results.add(test7);
    yield TspuAuditTestFinished(test7);

    final failedKeys = results
        .where((r) => r.status == TspuTestStatus.fail && r.verdictKey != null)
        .map((r) => r.verdictKey!)
        .toList();

    yield TspuAuditCompleted(
      TspuAuditReport(
        tests: results,
        logs: List.unmodifiable(logs),
        failedVerdictKeys: failedKeys,
        completedAt: DateTime.now(),
      ),
    );
  }

  Future<TspuTestResult> _runTest1(
    TspuAuditSettings settings,
    void Function(String) log,
  ) async {
    try {
      for (final host in settings.systemDnsHosts) {
        log('[INFO] lookup($host)...');
        final addresses = await InternetAddress.lookup(host)
            .timeout(settings.timeout);
        if (addresses.isEmpty) {
          log('[INFO] $host → empty result');
          return TspuTestResult(
            id: 1,
            status: TspuTestStatus.fail,
            detail: 'Empty DNS result for $host',
            verdictKey: TspuVerdictKey.systemDnsPoisoned,
          );
        }
        log('[INFO] $host → ${addresses.first.address}');
      }
      return const TspuTestResult(id: 1, status: TspuTestStatus.pass);
    } on SocketException catch (e) {
      return TspuTestResult(
        id: 1,
        status: TspuTestStatus.fail,
        detail: e.message,
        verdictKey: TspuVerdictKey.systemDnsPoisoned,
      );
    } on TimeoutException {
      return const TspuTestResult(
        id: 1,
        status: TspuTestStatus.fail,
        detail: 'Response timeout',
        verdictKey: TspuVerdictKey.systemDnsPoisoned,
      );
    } catch (e) {
      return TspuTestResult(
        id: 1,
        status: TspuTestStatus.error,
        detail: e.toString(),
      );
    }
  }

  Future<TspuTestResult> _runTest2(
    TspuAuditSettings settings,
    void Function(String) log,
  ) async {
    var anySuccess = false;
    final errors = <String>[];

    for (final server in settings.dnsServers) {
      log('[INFO] Probing DNS $server:53 (UDP)...');
      final udpOk = await _probeDnsUdp(server, settings.timeout, log);
      if (udpOk) {
        anySuccess = true;
        log('[INFO] UDP $server:53 → response received');
        continue;
      }

      log('[INFO] Probing DNS $server:53 (TCP)...');
      final tcpOk = await _probeDnsTcp(server, settings.timeout);
      if (tcpOk) {
        anySuccess = true;
        log('[INFO] TCP $server:53 → connected');
      } else {
        errors.add('$server: timeout');
      }
    }

    if (anySuccess) {
      return const TspuTestResult(id: 2, status: TspuTestStatus.pass);
    }
    return TspuTestResult(
      id: 2,
      status: TspuTestStatus.fail,
      detail: errors.join('; '),
      verdictKey: TspuVerdictKey.dnsPortBlocked,
    );
  }

  Future<bool> _probeDnsUdp(
    String server,
    Duration timeout,
    void Function(String) log,
  ) async {
    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = false;
      final query = _buildDnsQuery('google.com');
      socket.send(query, InternetAddress(server), 53);

      final completer = Completer<bool>();
      late StreamSubscription<RawSocketEvent> sub;
      Timer? timer;

      sub = socket.listen((event) {
        if (event == RawSocketEvent.read) {
          final dg = socket!.receive();
          if (dg != null && dg.data.isNotEmpty) {
            if (!completer.isCompleted) completer.complete(true);
          }
        }
      });

      timer = Timer(timeout, () {
        if (!completer.isCompleted) completer.complete(false);
      });

      final ok = await completer.future;
      await sub.cancel();
      timer.cancel();
      return ok;
    } catch (e) {
      log('[INFO] UDP error: $e');
      return false;
    } finally {
      socket?.close();
    }
  }

  Future<bool> _probeDnsTcp(String server, Duration timeout) async {
    Socket? socket;
    try {
      socket = await Socket.connect(server, 53, timeout: timeout);
      return true;
    } catch (_) {
      return false;
    } finally {
      await socket?.close();
    }
  }

  List<int> _buildDnsQuery(String domain) {
    final query = <int>[
      0x00,
      0x01,
      0x01,
      0x00,
      0x00,
      0x01,
      0x00,
      0x00,
      0x00,
      0x00,
      0x00,
      0x00,
    ];
    for (final label in domain.split('.')) {
      query.add(label.length);
      query.addAll(label.codeUnits);
    }
    query.add(0);
    query.addAll([0x00, 0x01, 0x00, 0x01]);
    return query;
  }

  Future<TspuTestResult> _runTest3(
    TspuAuditSettings settings,
    TspuTestResult test1,
    TspuTestResult test2,
    void Function(String) log,
  ) async {
    try {
      final client = HttpClient()..connectionTimeout = settings.timeout;
      var okCount = 0;

      final futures = settings.whitelistUrls.map((url) async {
        try {
          log('[INFO] GET $url');
          final uri = Uri.parse(url);
          final request = await client.getUrl(uri).timeout(settings.timeout);
          final response = await request.close().timeout(settings.timeout);
          final code = response.statusCode;
          log('[INFO] $url → HTTP $code');
          return code == 200;
        } catch (e) {
          log('[INFO] $url → error: $e');
          return false;
        }
      });

      final outcomes = await Future.wait(futures);
      okCount = outcomes.where((v) => v).length;
      client.close(force: true);

      final tests12Failed =
          test1.status == TspuTestStatus.fail &&
          test2.status == TspuTestStatus.fail;

      if (tests12Failed && okCount >= 2) {
        return TspuTestResult(
          id: 3,
          status: TspuTestStatus.fail,
          detail: '$okCount/${settings.whitelistUrls.length} gov URLs returned 200',
          verdictKey: TspuVerdictKey.whitelistMode,
        );
      }

      return TspuTestResult(
        id: 3,
        status: TspuTestStatus.pass,
        detail: '$okCount/${settings.whitelistUrls.length} gov URLs OK',
      );
    } catch (e) {
      return TspuTestResult(
        id: 3,
        status: TspuTestStatus.error,
        detail: e.toString(),
      );
    }
  }

  Future<TspuTestResult> _runTest4(
    TspuAuditSettings settings,
    void Function(String) log,
  ) async {
    final ip = settings.ruvdsIp.trim();
    if (ip.isEmpty) {
      return const TspuTestResult(
        id: 4,
        status: TspuTestStatus.skip,
        detail: 'RuVDS IP not configured',
      );
    }

    const ports = [22, 80];
    final failures = <String>[];

    for (final port in ports) {
      Socket? socket;
      try {
        log('[INFO] TCP connect $ip:$port...');
        socket = await Socket.connect(ip, port, timeout: settings.timeout);
        log('[INFO] $ip:$port → connected');
      } on SocketException catch (e) {
        failures.add('$port: ${e.message}');
        log('[INFO] $ip:$port → ${e.message}');
      } on TimeoutException {
        failures.add('$port: timeout');
        log('[INFO] $ip:$port → timeout');
      } catch (e) {
        failures.add('$port: $e');
        log('[INFO] $ip:$port → $e');
      } finally {
        await socket?.close();
      }
    }

    if (failures.isEmpty) {
      return const TspuTestResult(id: 4, status: TspuTestStatus.pass);
    }
    if (failures.length == ports.length) {
      return TspuTestResult(
        id: 4,
        status: TspuTestStatus.fail,
        detail: failures.join('; '),
        verdictKey: TspuVerdictKey.hostingAsnBlocked,
      );
    }
    return TspuTestResult(
      id: 4,
      status: TspuTestStatus.pass,
      detail: 'Partial reachability: ${failures.join('; ')}',
    );
  }

  Future<TspuTestResult> _runTest5(
    TspuAuditSettings settings,
    void Function(String) log,
  ) async {
    SecureSocket? socket;
    Socket? raw;
    try {
      log(
        '[INFO] TLS ${settings.foreignTestIp}:${settings.customPort} SNI=gosuslugi.ru',
      );
      raw = await Socket.connect(
        settings.foreignTestIp,
        settings.customPort,
        timeout: settings.timeout,
      );
      socket = await SecureSocket.secure(
        raw,
        host: 'gosuslugi.ru',
        onBadCertificate: (_) => true,
      ).timeout(settings.timeout);
      log('[INFO] TLS handshake completed');
      return const TspuTestResult(id: 5, status: TspuTestStatus.pass);
    } on SocketException catch (e) {
      return TspuTestResult(
        id: 5,
        status: TspuTestStatus.fail,
        detail: e.message,
        verdictKey: TspuVerdictKey.ipSniMatching,
      );
    } on TimeoutException {
      return const TspuTestResult(
        id: 5,
        status: TspuTestStatus.fail,
        detail: 'TLS handshake timeout',
        verdictKey: TspuVerdictKey.ipSniMatching,
      );
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('Connection reset') ||
          msg.contains('Software caused connection abort')) {
        return TspuTestResult(
          id: 5,
          status: TspuTestStatus.fail,
          detail: msg,
          verdictKey: TspuVerdictKey.ipSniMatching,
        );
      }
      return TspuTestResult(
        id: 5,
        status: TspuTestStatus.error,
        detail: msg,
      );
    } finally {
      await socket?.close();
      await raw?.close();
    }
  }

  Future<TspuTestResult> _runTest6(
    TspuAuditSettings settings,
    void Function(String) log,
  ) async {
    const sni = 'gosuslugi.ru';
    final port443Ok = await _tryTlsHandshake(
      settings.balancerIp,
      443,
      sni,
      settings.timeout,
      log,
    );
    final portCustomOk = await _tryTlsHandshake(
      settings.balancerIp,
      settings.customPort,
      sni,
      settings.timeout,
      log,
    );

    if (port443Ok == null || portCustomOk == null) {
      return TspuTestResult(
        id: 6,
        status: TspuTestStatus.error,
        detail: 'Balancer ${settings.balancerIp} unreachable',
      );
    }

    if (port443Ok && !portCustomOk) {
      return TspuTestResult(
        id: 6,
        status: TspuTestStatus.fail,
        detail: '443 OK, ${settings.customPort} blocked',
        verdictKey: TspuVerdictKey.portFiltering,
      );
    }

    return TspuTestResult(
      id: 6,
      status: TspuTestStatus.pass,
      detail: '443=$port443Ok, ${settings.customPort}=$portCustomOk',
    );
  }

  /// Returns null if balancer unreachable, true/false for handshake result.
  Future<bool?> _tryTlsHandshake(
    String ip,
    int port,
    String sni,
    Duration timeout,
    void Function(String) log,
  ) async {
    SecureSocket? socket;
    Socket? raw;
    try {
      log('[INFO] TLS $ip:$port SNI=$sni');
      raw = await Socket.connect(ip, port, timeout: timeout);
      socket = await SecureSocket.secure(
        raw,
        host: sni,
        onBadCertificate: (_) => true,
      ).timeout(timeout);
      log('[INFO] $ip:$port → handshake OK');
      return true;
    } on TimeoutException {
      log('[INFO] $ip:$port → timeout');
      return false;
    } on SocketException catch (e) {
      log('[INFO] $ip:$port → ${e.message}');
      if (e.message.contains('Connection refused') ||
          e.message.contains('Network is unreachable')) {
        return null;
      }
      return false;
    } catch (e) {
      log('[INFO] $ip:$port → $e');
      return false;
    } finally {
      await socket?.close();
      await raw?.close();
    }
  }

  Future<TspuTestResult> _runTest7(
    TspuAuditSettings settings,
    void Function(String) log,
  ) async {
    HttpClient? client;
    try {
      client = HttpClient();
      client.badCertificateCallback = (_, __, ___) => true;
      client.connectionTimeout = settings.timeout;

      final uri = Uri.parse('https://${settings.balancerIp}/');
      log(
        '[INFO] GET $uri Host=${settings.domainFrontingHost} (cert verify off)',
      );
      final request = await client.getUrl(uri).timeout(settings.timeout);
      request.headers.set(HttpHeaders.hostHeader, settings.domainFrontingHost);
      final response = await request.close().timeout(settings.timeout);
      final code = response.statusCode;
      log('[INFO] Response HTTP $code');

      // Drain body to avoid resource leak.
      await response.drain<void>();

      if (code == 503) {
        return TspuTestResult(
          id: 7,
          status: TspuTestStatus.fail,
          detail: 'HTTP 503 Service Unavailable',
          verdictKey: TspuVerdictKey.balancerProtection,
        );
      }
      return TspuTestResult(
        id: 7,
        status: TspuTestStatus.pass,
        detail: 'HTTP $code',
      );
    } on TimeoutException {
      return const TspuTestResult(
        id: 7,
        status: TspuTestStatus.error,
        detail: 'Request timeout',
      );
    } catch (e) {
      return TspuTestResult(
        id: 7,
        status: TspuTestStatus.error,
        detail: e.toString(),
      );
    } finally {
      client?.close(force: true);
    }
  }
}
