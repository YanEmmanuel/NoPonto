import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../core/config/app_config.dart';
import '../models/live_vehicle.dart';

/// Client WebSocket (Socket.IO) conectado EXCLUSIVAMENTE ao namespace `/realtime`
/// da API NestJS do NoPonto.
class NoPontoSocketClient {
  io.Socket? _socket;
  String? _activeRouteCode;
  String? _activeStopCode;
  String? _presenceSessionId;
  Timer? _presenceHeartbeat;

  final _vehiclesController =
      StreamController<VehiclesUpdateEvent>.broadcast();
  final _presenceController = StreamController<StopPresenceEvent>.broadcast();
  final _connectionController = StreamController<bool>.broadcast();

  Stream<VehiclesUpdateEvent> get vehiclesStream => _vehiclesController.stream;
  Stream<StopPresenceEvent> get stopPresenceStream =>
      _presenceController.stream;
  Stream<bool> get connectionStream => _connectionController.stream;
  bool get isConnected => _socket?.connected ?? false;

  void connect() {
    if (_socket != null) {
      if (!_socket!.connected) _socket!.connect();
      return;
    }

    final socket = io.io(
      AppConfig.realtimeSocketUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .enableAutoConnect()
          .enableReconnection()
          .setReconnectionDelay(1500)
          .setReconnectionDelayMax(10000)
          .build(),
    );

    socket.onConnect((_) {
      _connectionController.add(true);
      if (_activeRouteCode != null) {
        socket.emit('subscribe:route', {'routeCode': _activeRouteCode});
      }
      if (_activeStopCode != null) {
        socket.emit('presence:join_stop', {
          'stopCode': _activeStopCode,
          'sessionId': _presenceSessionId,
        });
      }
    });

    socket.onDisconnect((_) {
      _connectionController.add(false);
    });

    socket.on('vehicles:update', (raw) {
      try {
        if (raw is Map<String, dynamic>) {
          _vehiclesController.add(VehiclesUpdateEvent.fromJson(raw));
        } else if (raw is Map) {
          _vehiclesController.add(
            VehiclesUpdateEvent.fromJson(Map<String, dynamic>.from(raw)),
          );
        }
      } catch (_) {}
    });

    socket.on('stop:presence', (raw) {
      try {
        if (raw is Map<String, dynamic>) {
          _presenceController.add(StopPresenceEvent.fromJson(raw));
        } else if (raw is Map) {
          _presenceController.add(
            StopPresenceEvent.fromJson(Map<String, dynamic>.from(raw)),
          );
        }
      } catch (_) {}
    });

    _socket = socket;
  }

  void subscribeRoute(String routeCode) {
    connect();
    if (_activeRouteCode != null && _activeRouteCode != routeCode) {
      _socket?.emit('unsubscribe:route', {'routeCode': _activeRouteCode});
    }
    _activeRouteCode = routeCode;
    _socket?.emit('subscribe:route', {'routeCode': routeCode});
  }

  void unsubscribeCurrentRoute() {
    if (_activeRouteCode != null) {
      _socket?.emit('unsubscribe:route', {'routeCode': _activeRouteCode});
      _activeRouteCode = null;
    }
  }

  /// Radar da Parada: anuncia presença anônima com heartbeat a cada 90s.
  void joinStopPresence(String stopCode, String sessionId) {
    connect();
    if (_activeStopCode != null && _activeStopCode != stopCode) {
      _socket?.emit('presence:leave_stop', {
        'stopCode': _activeStopCode,
        'sessionId': _presenceSessionId,
      });
    }
    _activeStopCode = stopCode;
    _presenceSessionId = sessionId;
    _socket?.emit('presence:join_stop', {
      'stopCode': stopCode,
      'sessionId': sessionId,
    });

    _presenceHeartbeat?.cancel();
    _presenceHeartbeat = Timer.periodic(const Duration(seconds: 90), (_) {
      if (_activeStopCode != null && (_socket?.connected ?? false)) {
        _socket?.emit('presence:join_stop', {
          'stopCode': _activeStopCode,
          'sessionId': _presenceSessionId,
        });
      }
    });
  }

  void leaveStopPresence() {
    _presenceHeartbeat?.cancel();
    _presenceHeartbeat = null;
    if (_activeStopCode != null) {
      _socket?.emit('presence:leave_stop', {
        'stopCode': _activeStopCode,
        'sessionId': _presenceSessionId,
      });
      _activeStopCode = null;
    }
  }

  /// Crowdsourcing Passivo (Modo Viagem): envia telemetria anônima ao backend.
  void sendCrowdsourcePing({
    required String ephemeralSessionId,
    required String routeCode,
    String? vehiclePrefix,
    required double lat,
    required double lng,
    double? speedKmh,
    double? accuracyMeters,
  }) {
    connect();
    _socket?.emit('telemetry:crowdsource_ping', {
      'ephemeralSessionId': ephemeralSessionId,
      'routeCode': routeCode,
      if (vehiclePrefix != null) 'vehiclePrefix': vehiclePrefix,
      'lat': lat,
      'lng': lng,
      if (speedKmh != null) 'speedKmh': speedKmh,
      if (accuracyMeters != null) 'accuracyMeters': accuracyMeters,
      'timestamp': DateTime.now().toUtc().toIso8601String(),
    });
  }

  void dispose() {
    unsubscribeCurrentRoute();
    leaveStopPresence();
    _socket?.dispose();
    _socket = null;
    _vehiclesController.close();
    _presenceController.close();
    _connectionController.close();
  }
}
