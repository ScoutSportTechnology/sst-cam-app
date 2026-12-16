import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_vlc_player/flutter_vlc_player.dart';
import 'package:logging/logging.dart';

import '../models/wifi.dart';
import '../services/log_service.dart';
import '../state/device_health.dart' show captureBlockedProvider;
import '../wifi/wifi_providers.dart';
import '../theme/tokens.dart';
import 'wf_button.dart';
import 'wf_card.dart';

final _log = Logger('LivePreview');

/// 16:9 live preview surface. Plays the camera's RTSP H.264 stream via VLC
/// when the WiFi Direct group is up and the descriptor URL is reachable;
/// falls back to the wireframe striped placeholder otherwise (no descriptor or
/// VLC error). In dev the descriptor URL points at the mock-camera-wifi
/// container; in stage/prod it points at the real camera.
///
/// Preview on/off state is shared via [livePreviewEnabledProvider] (keyed by
/// deviceId) so multiple surfaces on different pages stay in sync.
///
/// Pass [showButtons] = false when the parent manages the Preview/Stop toggle
/// externally (e.g. the main camera card's action row). Default true shows
/// the toggle buttons inside the surface itself.
///
/// Pass [autoStart] = true when using the widget outside the orchestrated app
/// shell (e.g. tests that mount without wifiHandoffProvider). Idempotent.
class LivePreviewView extends ConsumerStatefulWidget {
  const LivePreviewView({
    super.key,
    required this.deviceId,
    this.label,
    this.height,
    this.aspect,
    this.autoStart = false,
    this.showButtons = true,
    this.paused = false,
    this.isStreaming = false,
  });

  final String? deviceId;
  final String? label;
  final double? height;
  final double? aspect;
  final bool autoStart;

  /// Whether the camera is actively live-streaming (RTMP egress). The LIVE badge
  /// is shown ONLY in this case — for a plain local preview you can already tell
  /// it's live from the moving feed, so no badge is drawn.
  final bool isStreaming;

  /// Whether to render Preview / Stop toggle buttons inside this surface.
  /// Set false when the parent provides external controls.
  final bool showButtons;

  /// When true this surface releases its RTSP/VLC client (but keeps the shared
  /// [livePreviewEnabledProvider] on). Set it for a surface that is mounted but
  /// not visible — the home and match preview cards are BOTH alive in the tab
  /// shell's IndexedStack, and two VLC clients on one single-stream RTSP server
  /// makes the second stall on "waiting for frames". Only the active tab's
  /// surface should hold the client; it resumes automatically when un-paused.
  final bool paused;

  /// How long a dead VLC client (errored, or stalled after playing) waits
  /// before the automatic teardown → recreate cycle. Long enough to not
  /// hammer a camera that is mid-restart, short enough to feel automatic.
  static const vlcRestartDelay = Duration(seconds: 3);

  /// Cadence of the silent-stall watchdog (see [stallWindow]).
  static const stallCheckInterval = Duration(seconds: 2);

  /// How long the client may sit with no observable progress (position and
  /// playing state both frozen) before it is treated as silently stalled and
  /// cycled. Field bug (2026-07-08, real Jetson + phone): when the camera's
  /// pipeline restarts under the preview, VLC often neither errors nor
  /// transitions to stopped/ended — it pins on a frozen frame ("playing") or
  /// sits in buffering forever, so the error/stop-edge restart above never
  /// fired and the pane needed a manual Stop → Preview. Generous enough to
  /// ride out a slow RTSP (re)connect, short enough to feel automatic.
  static const stallWindow = Duration(seconds: 8);

  @override
  ConsumerState<LivePreviewView> createState() => _LivePreviewViewState();
}

class _LivePreviewViewState extends ConsumerState<LivePreviewView> {
  String? _autoStartedFor;
  VlcPlayerController? _vlc;
  String? _vlcUrl;
  bool _vlcError = false;
  bool _vlcPlaying = false;
  bool _wifiRecoveryFailed = false;
  Timer? _vlcRestartTimer;

  // Silent-stall watchdog state — see [LivePreviewView.stallWindow]. Progress
  // is "position moved or playing state changed"; when neither happens for a
  // whole stall window (counted in watchdog ticks, so the logic follows the
  // timer rather than the wall clock) the client is cycled like an explicit
  // error would be.
  Timer? _stallTicker;
  Duration _stallLastPosition = Duration.zero;
  PlayingState? _stallLastState;
  int _stallTicksWithoutProgress = 0;
  static final int _stallTickLimit =
      LivePreviewView.stallWindow.inMilliseconds ~/
      LivePreviewView.stallCheckInterval.inMilliseconds;
  // Frozen-frame detection ("playing" but position pinned) is armed only once
  // the position has been seen advancing for THIS controller — on a source
  // where VLC never reports position (so a frozen position is meaningless)
  // the watchdog must not cycle a healthy stream every window.
  bool _sawPositionAdvance = false;

  void _enablePreview() {
    ref.read(livePreviewEnabledProvider(widget.deviceId).notifier).state = true;
  }

  void _disablePreview() {
    ref.read(livePreviewEnabledProvider(widget.deviceId).notifier).state =
        false;
  }

  /// Disposes [controller], swallowing the LateError that
  /// VlcPlayerController.dispose() throws when its native view never attached
  /// (preview torn down before the platform view initialised, or headless
  /// test env). Nothing to release in that case.
  void _disposeVlc(VlcPlayerController? controller) {
    if (controller == null) return;
    controller.removeListener(_onVlcChange);
    // dispose() is async and completes with a LateError if its native view
    // never attached — handle it on the future, not via a sync try/catch.
    // ignore: discarded_futures
    controller.dispose().catchError((Object e) {
      _log.warn('VLC dispose skipped ($e)');
    });
  }

  void _tearDownVlc() {
    _vlcRestartTimer?.cancel();
    _vlcRestartTimer = null;
    _stallTicker?.cancel();
    _stallTicker = null;
    _disposeVlc(_vlc);
    _vlc = null;
    _vlcUrl = null;
    _vlcError = false;
    _vlcPlaying = false;
  }

  @override
  void dispose() {
    _vlcRestartTimer?.cancel();
    _stallTicker?.cancel();
    _disposeVlc(_vlc);
    super.dispose();
  }

  void _checkStall() {
    final value = _vlc?.value;
    if (value == null) return;
    final positionMoved = value.position != _stallLastPosition;
    if (positionMoved || value.playingState != _stallLastState) {
      _stallLastPosition = value.position;
      _stallLastState = value.playingState;
      _stallTicksWithoutProgress = 0;
      if (positionMoved) _sawPositionAdvance = true;
      return;
    }
    if (value.playingState == PlayingState.paused) return;
    if (++_stallTicksWithoutProgress < _stallTickLimit) return;
    // Frozen frame while "playing" (armed once position proved live), or
    // pinned pre-playback (buffering/initializing/stopped limbo with no error
    // event) — either way nothing will ever move again without a cycle.
    final frozenPlaying = value.isPlaying && _sawPositionAdvance;
    final pinnedStarting = !value.isPlaying;
    if (frozenPlaying || pinnedStarting) _scheduleVlcRestart();
  }

  void _onVlcChange() {
    final value = _vlc?.value;
    if (value == null) return;
    final hasError = value.hasError;
    final isPlaying = value.isPlaying;
    // A dead client never comes back on its own — an errored player (e.g. the
    // RTSP connect raced the camera's pipeline restart right after the health
    // gate lifted) or a stream that was playing and then stopped/ended (the
    // camera died mid-preview) stays dead until it gets a fresh stop → play
    // cycle. Schedule the same teardown → recreate a manual Stop → Preview
    // performs, so the pane auto-resumes instead of pinning on a placeholder.
    final stalled =
        _vlcPlaying &&
        !isPlaying &&
        (value.playingState == PlayingState.stopped ||
            value.playingState == PlayingState.ended);
    if (hasError || stalled) _scheduleVlcRestart();
    if ((hasError != _vlcError || isPlaying != _vlcPlaying) && mounted) {
      setState(() {
        _vlcError = hasError;
        _vlcPlaying = isPlaying;
      });
    }
  }

  void _scheduleVlcRestart() {
    if (_vlcRestartTimer?.isActive ?? false) return;
    _vlcRestartTimer = Timer(LivePreviewView.vlcRestartDelay, () {
      if (!mounted) return;
      // Release the dead client. The rebuild recreates a fresh controller
      // (the URL was cleared) while `shouldStream` still holds; if the next
      // attempt dies too, its own error/stall schedules the next cycle.
      setState(_tearDownVlc);
    });
  }

  void _swapVlcController(String url) {
    _disposeVlc(_vlc);
    final controller = VlcPlayerController.network(
      url,
      hwAcc: HwAcc.full,
      autoPlay: true,
      options: VlcPlayerOptions(
        rtp: VlcRtpOptions([VlcRtpOptions.rtpOverRtsp(true)]),
      ),
    );
    controller.addListener(_onVlcChange);
    _vlc = controller;
    _vlcUrl = url;
    _vlcError = false;
    _vlcPlaying = false;
    // Fresh watchdog per controller — a rebound client starts with a clean
    // progress baseline and re-proves its position signal.
    _stallLastPosition = controller.value.position;
    _stallLastState = controller.value.playingState;
    _stallTicksWithoutProgress = 0;
    _sawPositionAdvance = false;
    _stallTicker?.cancel();
    _stallTicker = Timer.periodic(
      LivePreviewView.stallCheckInterval,
      (_) => _checkStall(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final deviceId = widget.deviceId;

    // Optional fallback for callers that aren't using the orchestrator.
    if (widget.autoStart && deviceId != null && _autoStartedFor != deviceId) {
      _autoStartedFor = deviceId;
      // ignore: unawaited_futures, discarded_futures
      ref.read(wifiServiceProvider).connectGroup(deviceId).catchError((_) {
        return const WifiDirectGroup(
          ssid: '',
          psk: '',
          groupOwnerIp: '',
          previewPort: 0,
          downloadPort: 0,
          role: '',
        );
      });
    }

    if (deviceId == null) {
      return ThumbPlaceholder(
        label: widget.label ?? 'NO CAMERA',
        height: widget.height,
        aspect: widget.aspect,
      );
    }

    // Tear down the VLC controller when preview is turned off.
    ref.listen<bool>(livePreviewEnabledProvider(deviceId), (prev, next) {
      if (!next && (prev ?? false)) {
        _tearDownVlc();
      }
    });

    final previewEnabled = ref.watch(livePreviewEnabledProvider(deviceId));
    // U3 health gate: live preview is a capture-start action — blocked while
    // the device is inoperable (or health unknown while connected). Same one
    // provider every surface gates off.
    final captureBlocked = ref.watch(captureBlockedProvider);

    // Preview is off — show placeholder (and optional Preview button).
    if (!previewEnabled) {
      _wifiRecoveryFailed = false;
      final offBody = widget.showButtons
          ? Stack(
              fit: StackFit.expand,
              children: [
                ThumbPlaceholder(label: widget.label ?? 'PREVIEW'),
                Center(
                  child: WfButton(
                    label: 'Preview',
                    variant: WfButtonVariant.outline,
                    size: WfButtonSize.sm,
                    leading: const Icon(
                      Icons.play_arrow_rounded,
                      size: 13,
                      color: T.ink,
                    ),
                    onPressed: captureBlocked ? null : _enablePreview,
                  ),
                ),
              ],
            )
          : ThumbPlaceholder(label: widget.label ?? 'PREVIEW');

      if (widget.height != null) {
        return SizedBox(
          height: widget.height,
          width: double.infinity,
          child: offBody,
        );
      }
      return AspectRatio(aspectRatio: widget.aspect ?? 16 / 9, child: offBody);
    }

    // Preview is on — read WiFi/frame state.
    final wifiState = ref
        .watch(wifiConnectionStateProvider(deviceId))
        .valueOrNull;
    final stats = ref.watch(previewStatsProvider(deviceId)).valueOrNull;
    final descriptor = ref.watch(previewDescriptorProvider(deviceId));

    final wifiConnected = wifiState == WifiDirectState.connected;
    if (wifiConnected) _wifiRecoveryFailed = false;
    ref.listen(wifiConnectionStateProvider(deviceId), (previous, next) {
      if (previous?.valueOrNull != WifiDirectState.connected &&
          next.valueOrNull != WifiDirectState.connected) {
        return;
      }
      if (previewEnabled &&
          !widget.paused &&
          !captureBlocked &&
          (next.valueOrNull == WifiDirectState.idle ||
              next.valueOrNull == WifiDirectState.failed) &&
          next.valueOrNull != previous?.valueOrNull) {
        ref
            .read(wifiServiceProvider)
            .isCameraReachable(deviceId)
            .then((reachable) {
              if (mounted &&
                  !reachable &&
                  ref.read(wifiConnectionStateProvider(deviceId)).valueOrNull !=
                      WifiDirectState.connected) {
                setState(() => _wifiRecoveryFailed = true);
              }
            })
            .catchError((Object e) {
              if (mounted &&
                  ref.read(wifiConnectionStateProvider(deviceId)).valueOrNull !=
                      WifiDirectState.connected) {
                setState(() => _wifiRecoveryFailed = true);
              }
              _log.warn('WiFi recovery failed: $e');
            });
      }
    });

    // Spin up / replace the VLC controller only while it can actually attach +
    // play: preview on, this surface visible (not paused), and WiFi connected
    // with a descriptor URL. Creating a controller before WiFi is up (or on an
    // off-tab surface) yields an ORPHAN that never mounts a platform view — its
    // dispose then throws a LateInitializationError on `_viewId` and the preview
    // can get stuck on the placeholder. A paused/disconnected surface releases
    // its client (and the active, reconnected one auto-recreates here), so only
    // the visible surface holds a client on the single-stream RTSP server.
    // The health gate also releases a RUNNING preview's client: a camera down
    // mid-preview stops delivering frames anyway — show the explicit
    // unavailable state instead of a silent frozen/blank feed (R7). The
    // teardown clears `_vlcUrl`, so the moment the gate lifts (inoperable →
    // OK) this same block mints a fresh controller and playback auto-resumes
    // — no manual Stop → Preview needed. If that reconnect races the camera's
    // pipeline restart and errors/stalls, `_onVlcChange` schedules another
    // stop → play cycle until frames flow again.
    final shouldStream =
        previewEnabled && !widget.paused && wifiConnected && !captureBlocked;
    if (shouldStream) {
      final url = descriptor?.url;
      if (url != null && url != _vlcUrl) {
        _swapVlcController(url);
      } else if (url == null && _vlc != null) {
        _tearDownVlc();
      }
    } else if (_vlc != null) {
      _tearDownVlc();
    }

    final showVlc = wifiConnected && _vlc != null && !_vlcError;
    // Liveness is driven by VLC actually decoding frames, not by the
    // previewFrameProvider heartbeat — the real backend's previewFrames() stream
    // is empty (pending firmware wiring), so frame is always null and the preview
    // stayed pinned at "WAITING FOR FRAMES" even while video was playing.
    final vlcPlaying = showVlc && _vlcPlaying;
    // The LIVE badge means "broadcasting", not "preview is moving" — show it only
    // while actually streaming and decoding frames.
    final showStreamBadge = widget.isStreaming && vlcPlaying;

    // Drive the surface aspect from the stream's real geometry (the descriptor
    // carries width/height); a hardcoded 16:9 stretched non-16:9 streams.
    final streamAspect = (descriptor != null && descriptor.height > 0)
        ? descriptor.width / descriptor.height
        : null;

    // Lean recovery: the app never re-forms the group; the phone OS rejoins the
    // stable saved network on its own and `wifiState` flips back to connected,
    // which re-arms `shouldStream` above and auto-resumes VLC. So a transient
    // down state (the GO cycling, a re-form on a new match) is a *reconnecting*
    // wait, not an error — label it that way instead of a scary "FAILED", and it
    // clears itself once the OS is back. `idle`/null is the pre-connect initial
    // state (preview just turned on), kept distinct from a reconnect.
    final statusLabel = widget.paused
        ? (widget.label ?? 'PREVIEW')
        : captureBlocked
        ? 'CAMERA UNAVAILABLE'
        : _wifiRecoveryFailed && !wifiConnected
        ? 'WIFI · FAILED'
        : switch (wifiState) {
            WifiDirectState.starting ||
            WifiDirectState.failed ||
            WifiDirectState.stopping => 'RECONNECTING…',
            WifiDirectState.idle || null => widget.label ?? 'WIFI · IDLE',
            WifiDirectState.connected =>
              vlcPlaying ? 'LIVE' : 'WIFI · WAITING FOR FRAMES',
          };

    final body = Stack(
      fit: StackFit.expand,
      children: [
        if (showVlc)
          VlcPlayer(
            controller: _vlc!,
            aspectRatio: streamAspect ?? widget.aspect ?? 16 / 9,
            placeholder: const ThumbPlaceholder(),
          )
        else
          ThumbPlaceholder(label: statusLabel),
        // LIVE badge: top-right, only while live-streaming (not for plain preview).
        if (showStreamBadge)
          Positioned(right: 8, top: 8, child: _LiveBadge(stats: stats)),
        if (widget.showButtons)
          Positioned(
            right: 8,
            bottom: 8,
            child: WfButton(
              label: 'Stop',
              variant: WfButtonVariant.outline,
              size: WfButtonSize.sm,
              onPressed: _disablePreview,
            ),
          ),
      ],
    );

    if (widget.height != null) {
      return SizedBox(
        height: widget.height,
        width: double.infinity,
        child: body,
      );
    }
    return AspectRatio(
      aspectRatio: widget.aspect ?? streamAspect ?? 16 / 9,
      child: body,
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge({required this.stats});
  final PreviewStats? stats;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: T.bg.withValues(alpha: 0.85),
        border: Border.all(color: T.accent, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: T.accent,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            s == null
                ? 'LIVE'
                : 'LIVE · ${s.fps.toStringAsFixed(0)} FPS · ${s.kbps.toStringAsFixed(0)} KB/S',
            style: const TextStyle(
              fontFamily: T.mono,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: T.accent,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}
