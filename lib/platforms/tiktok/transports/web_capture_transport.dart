import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../../core/app_log.dart';
import '../../../core/live_event.dart';
import '../web/capture_script.dart';
import '../web/web_env.dart';
import '../webcast_decoder.dart';
import 'tiktok_transport.dart';

/// Built-in connection: no API key, no third-party server.
///
/// Opens the creator's TikTok LIVE page in a hidden in-app browser. TikTok's
/// own page handles signing and keeps the live connection alive; Leafious
/// listens to the data it receives (see [tiktokCaptureScript]).
class WebCaptureTransport implements TikTokTransport {
  WebCaptureTransport({this.decoder = const WebcastDecoder()});

  final WebcastDecoder decoder;
  HeadlessInAppWebView? _view;
  InAppWebViewController? _controller;
  Timer? _watchdog;
  DateTime? _lastFrame;
  bool _closed = false;
  bool _announced = false;
  DateTime? _socketDownSince;
  Timer? _viewerPoll;

  @override
  String get name => 'Built-in';

  @override
  Future<void> open({
    required String uniqueId,
    required Map<String, String> secrets,
    required void Function(LiveEvent event) onEvent,
    required void Function(TransportClosed closed) onClosed,
  }) async {
    await WebEnv.ensure();
    if (!WebEnv.available) throw StateError(WebEnv.problem ?? 'Built-in browser unavailable on this device.');
    _closed = false;
    final loaded = Completer<void>();

    void closeWith(TransportClosed c) {
      if (_closed) return;
      _closed = true;
      _watchdog?.cancel();
      _viewerPoll?.cancel();
      onClosed(c);
    }

    _view = HeadlessInAppWebView(
      webViewEnvironment: WebEnv.env,
      initialUrlRequest: URLRequest(url: WebUri('https://www.tiktok.com/@${Uri.encodeComponent(uniqueId)}/live')),
      initialSettings: WebEnv.settings(),
      initialUserScripts: UnmodifiableListView<UserScript>([
        UserScript(source: tiktokCaptureScript, injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START),
      ]),
      onWebViewCreated: (controller) {
        _controller = controller;
        controller.addJavaScriptHandler(
          handlerName: 'ldFrame',
          callback: (data) {
            final a = WebEnv.args(data);
            if (a.isEmpty || _closed) return null;
            try {
              final bytes = base64Decode(a.first as String);
              _lastFrame = DateTime.now(); // any frame (even a heartbeat) means the line is alive
              final decoded = decoder.decodeFrame(bytes);
              if (decoded.events.isNotEmpty) {
                if (!_announced) {
                  _announced = true;
                  onEvent(RoomInfoEvent(platform: PlatformId.tiktok, title: '@$uniqueId'));
                }
                decoded.events.forEach(onEvent);
              }
            } catch (_) {/* ignore undecodable frames */}
            return null;
          },
        );
        controller.addJavaScriptHandler(
          handlerName: 'ldSocket',
          callback: (data) {
            final a = WebEnv.args(data);
            final m = a.isNotEmpty && a.first is Map ? a.first as Map : const {};
            final state = '${m['state'] ?? ''}';
            if (state == 'close') {
              _socketDownSince ??= DateTime.now();
              AppLog.i('tiktok: page connection closed (${m['code']})');
            } else if (state == 'open') {
              _socketDownSince = null;
              AppLog.i('tiktok: page connection open');
            }
            return null;
          },
        );
      },
      onLoadStop: (controller, url) {
        if (!loaded.isCompleted) loaded.complete();
      },
      onReceivedError: (controller, request, error) {
        if (request.isForMainFrame == true && !loaded.isCompleted) {
          loaded.completeError(StateError('Could not reach TikTok: ${error.description}'));
        }
      },
    );

    await _view!.run();
    await loaded.future.timeout(const Duration(seconds: 45), onTimeout: () {});

    // Ask TikTok (from inside its own page) whether this creator is live.
    final status = await _liveStatus(uniqueId);
    if (status == _Live.notLive) {
      await close();
      throw _NotLive(uniqueId);
    }
    if (status is _LiveInfo) {
      _announced = true;
      onEvent(RoomInfoEvent(platform: PlatformId.tiktok, roomId: status.roomId, title: status.title));
    }

    // Viewer count straight from TikTok every 20 s (the live data only
    // sends it now and then, which made the count look stuck).
    _viewerPoll = Timer.periodic(const Duration(seconds: 20), (_) async {
      if (_closed) return;
      final s = await _liveStatus(uniqueId);
      if (s is _LiveInfo && s.viewers != null && s.viewers! >= 0) {
        onEvent(ViewerCountEvent(platform: PlatformId.tiktok, viewers: s.viewers!));
      }
    });
    if (status is _LiveInfo && status.viewers != null) {
      onEvent(ViewerCountEvent(platform: PlatformId.tiktok, viewers: status.viewers!));
    }

    final started = DateTime.now();
    _watchdog = Timer.periodic(const Duration(seconds: 15), (_) async {
      if (_closed) return;
      final now = DateTime.now();
      if (_lastFrame == null && now.difference(started) > const Duration(seconds: 45)) {
        final s = await _liveStatus(uniqueId);
        closeWith(s == _Live.notLive
            ? TransportClosed(reason: '@$uniqueId is not live right now', retry: false, code: 4404)
            : const TransportClosed(reason: 'TikTok is not sending live data yet', retry: true));
      } else if ((_socketDownSince != null &&
              now.difference(_socketDownSince!) > const Duration(seconds: 30) &&
              (_lastFrame == null || now.difference(_lastFrame!) > const Duration(seconds: 30))) ||
          (_lastFrame != null && now.difference(_lastFrame!) > const Duration(seconds: 90))) {
        AppLog.i('tiktok: live data stalled - reconnecting');
        final s = await _liveStatus(uniqueId);
        closeWith(s == _Live.notLive
            ? const TransportClosed(reason: 'The stream ended', retry: false, code: 4005)
            : const TransportClosed(reason: 'Live data stopped - refreshing', retry: true, retryAfter: Duration(seconds: 2)));
      }
    });
  }

  Future<Object> _liveStatus(String uniqueId) async {
    final c = _controller;
    if (c == null) return _Live.unknown;
    try {
      final res = await c.callAsyncJavaScript(
        functionBody: '''
          const r = await fetch('/api-live/user/room/?aid=1988&sourceType=54&uniqueId=' + encodeURIComponent(u),
                                { credentials: 'include' });
          return await r.text();
        ''',
        arguments: {'u': uniqueId},
      );
      final text = res?.value;
      if (text is! String) return _Live.unknown;
      final json = jsonDecode(text);
      final data = json is Map ? json['data'] : null;
      if (data is! Map) return _Live.unknown;
      final room = data['liveRoom'];
      final user = data['user'];
      final status = room is Map ? room['status'] : null;
      if (status == 2) {
        final stats = room is Map ? room['liveRoomStats'] : null;
        final count = stats is Map ? stats['userCount'] : null;
        return _LiveInfo(
          roomId: user is Map ? '${user['roomId'] ?? ''}' : null,
          title: room is Map ? room['title'] as String? : null,
          viewers: count is num ? count.toInt() : null,
        );
      }
      if (status is int) return _Live.notLive;
      return _Live.unknown;
    } catch (_) {
      return _Live.unknown;
    }
  }

  @override
  Future<void> close() async {
    _closed = true;
    _watchdog?.cancel();
    _watchdog = null;
    _viewerPoll?.cancel();
    _viewerPoll = null;
    final v = _view;
    _view = null;
    _controller = null;
    try {
      await v?.dispose();
    } catch (_) {}
  }
}

enum _Live { notLive, unknown }

class _LiveInfo {
  _LiveInfo({this.roomId, this.title, this.viewers});
  final String? roomId;
  final String? title;
  final int? viewers;
}

class _NotLive extends StateError {
  _NotLive(String user) : super('@$user is not live right now. Start your LIVE, then tap Connect.');
}
