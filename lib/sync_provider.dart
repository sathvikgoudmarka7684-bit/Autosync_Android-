import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:local_auth/local_auth.dart';

class ClipboardEntry {
  final String id;
  final String type; // 'text', 'image', 'file'
  final String content; // text content, or local file path
  final String preview;
  final String? fileName;
  final int size;
  final int timestamp;
  final String source; // 'local', 'remote'
  bool favorite;

  ClipboardEntry({
    required this.id,
    required this.type,
    required this.content,
    required this.preview,
    this.fileName,
    required this.size,
    required this.timestamp,
    required this.source,
    this.favorite = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'content': content,
        'preview': preview,
        'fileName': fileName,
        'size': size,
        'timestamp': timestamp,
        'source': source,
        'favorite': favorite,
      };

  factory ClipboardEntry.fromJson(Map<String, dynamic> json) => ClipboardEntry(
        id: json['id'] ?? '',
        type: json['type'] ?? 'text',
        content: json['content'] ?? '',
        preview: json['preview'] ?? '',
        fileName: json['fileName'],
        size: json['size'] ?? 0,
        timestamp: json['timestamp'] ?? DateTime.now().millisecondsSinceEpoch,
        source: json['source'] ?? 'local',
        favorite: json['favorite'] ?? false,
      );
}

class SyncProvider extends ChangeNotifier {
  WebSocketChannel? _channel;
  bool _isConnected = false;
  bool _isConnecting = false;
  String? _pairedPcName;
  String? _ip;
  String? _port;
  String? _token;

  List<ClipboardEntry> _history = [];
  String _lastLocalText = '';
  Timer? _clipboardTimer;
  SharedPreferences? _prefs;

  // Security Lock
  bool _passcodeEnabled = false;
  bool _biometricEnabled = false;
  String? _passcode;
  final LocalAuthentication _localAuth = LocalAuthentication();

  bool get isConnected => _isConnected;
  bool get isConnecting => _isConnecting;
  String? get pairedPcName => _pairedPcName;
  List<ClipboardEntry> get history => _history;

  bool get passcodeEnabled => _passcodeEnabled;
  bool get biometricEnabled => _biometricEnabled;
  String? get passcode => _passcode;

  SyncProvider() {
    _initPrefs();
  }

  Future<void> _initPrefs() async {
    _prefs = await SharedPreferences.getInstance();
    _loadData();
    _startClipboardPolling();
  }

  void _loadData() {
    final historyJson = _prefs?.getStringList('history') ?? [];
    _history = historyJson
        .map((item) => ClipboardEntry.fromJson(jsonDecode(item)))
        .toList();

    _ip = _prefs?.getString('ip');
    _port = _prefs?.getString('port');
    _token = _prefs?.getString('token');
    _pairedPcName = _prefs?.getString('pairedPcName');

    _passcodeEnabled = _prefs?.getBool('passcodeEnabled') ?? false;
    _biometricEnabled = _prefs?.getBool('biometricEnabled') ?? false;
    _passcode = _prefs?.getString('passcode');

    if (_ip != null && _port != null && _token != null) {
      connect();
    } else {
      notifyListeners();
    }
  }

  Future<void> _saveHistory() async {
    final historyJson = _history.map((item) => jsonEncode(item.toJson())).toList();
    await _prefs?.setStringList('history', historyJson);
  }

  // Security configurations
  Future<void> setPasscode(String? code) async {
    _passcode = code;
    _passcodeEnabled = code != null && code.isNotEmpty;
    if (code != null) {
      await _prefs?.setString('passcode', code);
    } else {
      await _prefs?.remove('passcode');
    }
    await _prefs?.setBool('passcodeEnabled', _passcodeEnabled);
    notifyListeners();
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    _biometricEnabled = enabled;
    await _prefs?.setBool('biometricEnabled', enabled);
    notifyListeners();
  }

  Future<bool> authenticateBiometric() async {
    try {
      final bool canAuthenticateWithBiometrics = await _localAuth.canCheckBiometrics;
      final bool canAuthenticate = canAuthenticateWithBiometrics || await _localAuth.isDeviceSupported();
      if (!canAuthenticate) return false;

      return await _localAuth.authenticate(
        localizedReason: 'Authenticate to access Auto Clipboard Sync',
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
    } catch (e) {
      debugPrint('Biometric auth error: $e');
      return false;
    }
  }

  // Connect via QR data string (JSON format)
  Future<bool> connectWithQr(String qrData) async {
    try {
      final data = jsonDecode(qrData);
      _ip = data['ip'];
      _port = data['port'].toString();
      _token = data['token'];

      await _prefs?.setString('ip', _ip!);
      await _prefs?.setString('port', _port!);
      await _prefs?.setString('token', _token!);

      return await connect();
    } catch (e) {
      debugPrint('QR Parse error: $e');
      return false;
    }
  }

  Future<bool> connect() async {
    if (_ip == null || _port == null || _token == null) return false;
    _isConnecting = true;
    _isConnected = false;
    notifyListeners();

    final wsUrl = 'ws://$_ip:$_port';
    debugPrint('Connecting to WS: $wsUrl');

    try {
      _channel?.sink.close();
      _channel = IOWebSocketChannel.connect(
        Uri.parse(wsUrl),
        connectTimeout: const Duration(seconds: 5),
      );

      _channel!.stream.listen(
        (message) => _onMessageReceived(message),
        onError: (err) {
          debugPrint('WS Error: $err');
          _onDisconnected();
        },
        onDone: () {
          debugPrint('WS Done / Closed');
          _onDisconnected();
        },
      );

      // Perform handshake
      _sendAuthHandshake();
      return true;
    } catch (e) {
      debugPrint('Connection exception: $e');
      _onDisconnected();
      return false;
    }
  }

  void disconnect() {
    _channel?.sink.close();
    _ip = null;
    _port = null;
    _token = null;
    _pairedPcName = null;

    _prefs?.remove('ip');
    _prefs?.remove('port');
    _prefs?.remove('token');
    _prefs?.remove('pairedPcName');

    _onDisconnected();
  }

  void _onDisconnected() {
    _isConnected = false;
    _isConnecting = false;
    notifyListeners();
  }

  void _sendAuthHandshake() {
    final payload = {
      'type': 'auth',
      'token': _token,
      'deviceName': 'Android Client',
      'os': 'Android',
      'platform': 'android'
    };
    _channel?.sink.add(jsonEncode(payload));
  }

  void _onMessageReceived(dynamic rawMessage) {
    try {
      final message = jsonDecode(rawMessage.toString());
      final type = message['type'];

      if (type == 'auth_success') {
        _isConnected = true;
        _isConnecting = false;
        _pairedPcName = message['serverName'] ?? 'Windows PC';
        _prefs?.setString('pairedPcName', _pairedPcName!);
        notifyListeners();
        debugPrint('Authentication successful!');
      } else if (type == 'auth_failed') {
        debugPrint('Authentication failed!');
        disconnect();
      } else if (type == 'clipboard') {
        final data = message['data'];
        _applyRemoteClipboard(data);
      }
    } catch (e) {
      debugPrint('Error parsing message: $e');
    }
  }

  void _applyRemoteClipboard(dynamic data) {
    if (data['type'] == 'text') {
      final text = data['content'] ?? '';
      if (text.isNotEmpty && text != _lastLocalText) {
        _lastLocalText = text;
        Clipboard.setData(ClipboardData(text: text));

        _addHistoryEntry(ClipboardEntry(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          type: 'text',
          content: text,
          preview: text.length > 200 ? text.substring(0, 200) : text,
          size: utf8.encode(text).length,
          timestamp: DateTime.now().millisecondsSinceEpoch,
          source: 'remote',
        ));
      }
    } else if (data['type'] == 'file' || data['type'] == 'image') {
      // Receives relayed file metadata from other clients/PC
      final content = data['content'] ?? '';
      final name = data['fileName'] ?? 'Unnamed File';
      _addHistoryEntry(ClipboardEntry(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        type: data['type'],
        content: content,
        preview: 'Received File: $name',
        fileName: name,
        size: data['size'] ?? 0,
        timestamp: DateTime.now().millisecondsSinceEpoch,
        source: 'remote',
      ));
    }
  }

  void _startClipboardPolling() {
    _clipboardTimer = Timer.periodic(const Duration(milliseconds: 1000), (timer) async {
      try {
        final data = await Clipboard.getData(Clipboard.kTextPlain);
        final currentText = data?.text ?? '';

        if (currentText.isNotEmpty && currentText != _lastLocalText) {
          _lastLocalText = currentText;

          if (_isConnected) {
            _sendClipboardUpdate(currentText);
          }

          _addHistoryEntry(ClipboardEntry(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            type: 'text',
            content: currentText,
            preview: currentText.length > 200 ? currentText.substring(0, 200) : currentText,
            size: utf8.encode(currentText).length,
            timestamp: DateTime.now().millisecondsSinceEpoch,
            source: 'local',
          ));
        }
      } catch (e) {
        // Silently ignore clipboard exceptions
      }
    });
  }

  void _sendClipboardUpdate(String text) {
    if (!_isConnected) return;
    final payload = {
      'type': 'clipboard',
      'data': {
        'type': 'text',
        'content': text,
      }
    };
    _channel?.sink.add(jsonEncode(payload));
  }

  void copyToLocalClipboard(String text) {
    _lastLocalText = text;
    Clipboard.setData(ClipboardData(text: text));
    _sendClipboardUpdate(text);
  }

  // Upload/Share file
  Future<void> uploadLocalFile(String fileName, int size, Uint8List fileBytes) async {
    final base64String = base64Encode(fileBytes);
    
    // Add locally to history
    final entry = ClipboardEntry(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      type: 'file',
      content: fileName,
      preview: 'Uploaded File: $fileName',
      fileName: fileName,
      size: size,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      source: 'local',
    );
    _addHistoryEntry(entry);

    // If connected, sync to Windows server
    if (_isConnected) {
      final payload = {
        'type': 'clipboard',
        'data': {
          'type': 'file',
          'content': base64String,
          'fileName': fileName,
          'size': size,
        }
      };
      _channel?.sink.add(jsonEncode(payload));
    }
  }

  void _addHistoryEntry(ClipboardEntry entry) {
    // Avoid duplicates in history based on content
    _history.removeWhere((item) => item.content == entry.content && item.type == entry.type);
    _history.insert(0, entry);
    if (_history.length > 100) {
      _history.removeLast();
    }
    _saveHistory();
    notifyListeners();
  }

  void clearHistory() {
    _history.clear();
    _saveHistory();
    notifyListeners();
  }

  void toggleFavorite(String id) {
    final index = _history.indexWhere((item) => item.id == id);
    if (index != -1) {
      _history[index].favorite = !_history[index].favorite;
      _saveHistory();
      notifyListeners();
    }
  }

  void deleteEntry(String id) {
    _history.removeWhere((item) => item.id == id);
    _saveHistory();
    notifyListeners();
  }

  @override
  void dispose() {
    _clipboardTimer?.cancel();
    _channel?.sink.close();
    super.dispose();
  }
}
