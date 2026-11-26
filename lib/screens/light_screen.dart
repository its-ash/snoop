import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:theme/theme.dart';

import '../core/spots.dart';
import '../platform/permissions.dart';
import '../services.dart';
import '../widgets/spot_overlay.dart';

/// Which light-based search the screen runs.
enum LightMode {
  ir(
    title: 'IR finder',
    kind: ScanKind.ir,
    what: 'IR LED',
    params: SpotParams.ir,
    steps: [
      'Turn off all lights and close the curtains. Make the room as dark as you can.',
      'Wait a few seconds for your eyes and the camera to adjust.',
      'Pan slowly around the room, especially toward the bed, bathroom and any sockets or clocks.',
      'Night-vision cameras show small white or purple dots. Rings mark dots that stay put.',
    ],
    tip: 'Many phone cameras show infrared as a purple or white glow. Try the front camera too: '
        'its infrared filter is often weaker.',
  ),
  glint(
    title: 'Lens glint finder',
    kind: ScanKind.glint,
    what: 'lens glint',
    params: SpotParams.glint,
    steps: [
      'Dim the room lights but keep it dim, not dark. The torch turns on by itself.',
      'Hold the phone steady and sweep slowly across walls, shelves and objects, about a metre away.',
      'A camera lens reflects the torch as a tiny bright point that stays bright as you move. Rings mark it.',
      'Move the phone a little. A real lens keeps flashing back; a shiny screw or sticker usually does not.',
    ],
    tip: 'The red view makes lens reflections easier to see by hiding other colors.',
  );

  const LightMode({
    required this.title,
    required this.kind,
    required this.what,
    required this.params,
    required this.steps,
    required this.tip,
  });

  final String title;
  final ScanKind kind;
  final String what;
  final SpotParams params;
  final List<String> steps;
  final String tip;
}

/// Colour matrices for the preview filters. They only reshape the camera
/// picture, they are not UI colors.
const List<double> _boostMatrix = [
  1.7, 0, 0, 0, -70, //
  0, 1.7, 0, 0, -70,
  0, 0, 1.7, 0, -70,
  0, 0, 0, 1, 0,
];

const List<double> _redMatrix = [
  1.4, 0.4, 0.4, 0, -40, //
  0, 0, 0, 0, 0,
  0, 0, 0, 0, 0,
  0, 0, 0, 1, 0,
];

/// Checks 2 and 3: a live camera view that rings small bright points.
class LightScreen extends StatefulWidget {
  const LightScreen({super.key, required this.services, required this.mode});

  final Services services;
  final LightMode mode;

  @override
  State<LightScreen> createState() => _LightScreenState();
}

enum _Phase { starting, ready, denied, blocked, unavailable }

class _LightScreenState extends State<LightScreen> with WidgetsBindingObserver {
  static const _frameGapMs = 100;

  final _tracker = SpotTracker();
  final _clock = Stopwatch();
  CameraController? _controller;
  Future<void>? _releasing;
  int _openGen = 0;
  List<CameraDescription> _cameras = const [];
  CameraDescription? _camera;
  _Phase _phase = _Phase.starting;
  List<Spot> _spots = const [];
  bool _enhance = true;
  bool _torch = true;
  bool _front = false;
  int _lastFrameMs = -1000;
  int _lastMax = 0;
  bool _busy = false;

  LightMode get _mode => widget.mode;
  Services get _s => widget.services;
  bool get _isGlint => _mode == LightMode.glint;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _torch = _isGlint;
    _enhance = !_isGlint;
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_release());
    _s.device.keepScreenOn(false);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      unawaited(_release());
    } else if (state == AppLifecycleState.resumed && _controller == null && _phase == _Phase.ready) {
      _open();
    }
  }

  Future<void> _start() async {
    setState(() => _phase = _Phase.starting);
    final perm = await _s.permissions.camera();
    if (!mounted) return;
    if (perm != PermState.granted) {
      setState(() => _phase = perm == PermState.blockedForever ? _Phase.blocked : _Phase.denied);
      return;
    }
    try {
      _cameras = await availableCameras();
    } catch (_) {
      _cameras = const [];
    }
    if (!mounted) return;
    if (_cameras.isEmpty) {
      setState(() => _phase = _Phase.unavailable);
      return;
    }
    await _s.device.keepScreenOn(true);
    if (!mounted) return;
    await _open();
  }

  CameraDescription? _pick() {
    final want = (_front && !_isGlint) ? CameraLensDirection.front : CameraLensDirection.back;
    for (final c in _cameras) {
      if (c.lensDirection == want) return c;
    }
    return _cameras.isEmpty ? null : _cameras.first;
  }

  Future<void> _disposeController(CameraController c) async {
    try {
      if (c.value.isStreamingImages) await c.stopImageStream();
      await c.setFlashMode(FlashMode.off);
    } catch (_) {}
    try {
      await c.dispose();
    } catch (_) {}
  }

  Future<void> _open() async {
    final gen = ++_openGen;
    await _releasing;
    if (!mounted || gen != _openGen) return;
    final cam = _pick();
    if (cam == null) {
      if (mounted) setState(() => _phase = _Phase.unavailable);
      return;
    }
    final c = CameraController(
      cam,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );
    try {
      await c.initialize();
      if (!mounted || gen != _openGen) {
        await _disposeController(c);
        return;
      }
      try {
        await c.setFlashMode(_torch && cam.lensDirection == CameraLensDirection.back ? FlashMode.torch : FlashMode.off);
      } catch (_) {
        // No flash on this camera.
      }
      if (!mounted || gen != _openGen) {
        await _disposeController(c);
        return;
      }
      _clock.start();
      await c.startImageStream(_onFrame);
      if (!mounted || gen != _openGen) {
        await _disposeController(c);
        return;
      }
      setState(() {
        _controller = c;
        _camera = cam;
        _phase = _Phase.ready;
      });
    } catch (_) {
      await _disposeController(c);
      if (mounted && gen == _openGen) setState(() => _phase = _Phase.unavailable);
    }
  }

  Future<void> _release() {
    _openGen++;
    final c = _controller;
    _controller = null;
    if (c == null) return _releasing ?? Future<void>.value();
    final prev = _releasing;
    late final Future<void> task;
    task = () async {
      await prev;
      await _disposeController(c);
    }().whenComplete(() {
      if (_releasing == task) _releasing = null;
    });
    _releasing = task;
    return task;
  }

  void _onFrame(CameraImage img) {
    final now = _clock.elapsedMilliseconds;
    if (_busy || now - _lastFrameMs < _frameGapMs || img.planes.isEmpty) return;
    _busy = true;
    _lastFrameMs = now;
    try {
      final y = img.planes.first;
      final found = findSpots(y.bytes, img.width, img.height, y.bytesPerRow, _mode.params);
      final confirmed = _tracker.update(found);
      final cam = _camera;
      final mapped = [
        for (final s in confirmed)
          () {
            final p = mapToPreview(
              s.x,
              s.y,
              sensorOrientation: cam?.sensorOrientation ?? 90,
              mirrored: cam?.lensDirection == CameraLensDirection.front,
            );
            return Spot(x: p.x, y: p.y, size: s.size, peak: s.peak, contrast: s.contrast);
          }(),
      ];
      if (mounted) setState(() => _spots = mapped);
      if (_tracker.maxConfirmed != _lastMax) {
        _lastMax = _tracker.maxConfirmed;
        _commit();
      }
    } finally {
      _busy = false;
    }
  }

  void _commit() {
    _s.results.set(
      _mode.kind,
      summarizeLight(maxConfirmed: _tracker.maxConfirmed, seconds: _clock.elapsed.inSeconds, what: _mode.what),
    );
  }

  Future<void> _switchCamera() async {
    _front = !_front;
    _tracker.reset();
    _lastMax = 0;
    _spots = const [];
    await _release();
    if (!mounted) return;
    await _open();
  }

  Future<void> _setTorch(bool on) async {
    setState(() => _torch = on);
    try {
      await _controller?.setFlashMode(on ? FlashMode.torch : FlashMode.off);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && _phase == _Phase.ready) _commit();
      },
      child: UiScaffold(
        appBar: UiAppBar(title: _mode.title, back: true),
        scrollable: true,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _children(context),
        ),
      ),
    );
  }

  List<Widget> _children(BuildContext context) {
    switch (_phase) {
      case _Phase.starting:
        return const [UiProgressBar.indeterminate(label: 'Starting the camera')];
      case _Phase.denied:
        return [
          UiEmptyState(
            icon: Icons.no_photography_rounded,
            title: 'Camera access needed',
            message: 'Snoop shows a live camera view to look for bright points. Nothing is saved or sent anywhere.',
            action: UiButton('Allow camera', onPressed: _start),
          ),
        ];
      case _Phase.blocked:
        return [
          UiEmptyState(
            icon: Icons.no_photography_rounded,
            title: 'Camera is blocked',
            message: 'Allow the camera for Snoop in the system settings, then come back.',
            action: UiButton('Open settings', onPressed: _s.permissions.openSettings),
          ),
        ];
      case _Phase.unavailable:
        return const [
          UiEmptyState(
            icon: Icons.videocam_off_rounded,
            title: 'Camera not available',
            message: 'The camera could not be started. Close other apps that use it and try again.',
          ),
        ];
      case _Phase.ready:
        return _ready(context);
    }
  }

  List<Widget> _ready(BuildContext context) {
    final c = _controller;
    final spotCount = _spots.length;
    return [
      if (c != null && c.value.isInitialized)
        ClipRRect(
          borderRadius: BorderRadius.circular(UiRadius.lg),
          child: AspectRatio(
            aspectRatio: 1 / c.value.aspectRatio,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _filtered(CameraPreview(c)),
                SpotOverlay(spots: _spots, color: context.colors.danger),
              ],
            ),
          ),
        ),
      const UiGap(UiSpace.md),
      UiAlert(
        spotCount == 0
            ? 'No steady bright points yet. Keep sweeping slowly.'
            : '$spotCount steady bright point${spotCount == 1 ? '' : 's'} ringed. Look at those places in person.',
        title: spotCount == 0 ? 'Looking' : 'Possible ${_mode.what}',
        status: spotCount == 0 ? UiStatus.info : UiStatus.warning,
      ),
      const UiGap(UiSpace.md),
      if (!_isGlint)
        UiSegmentedControl<bool>(
          const [UiSegment(false, label: 'Back camera'), UiSegment(true, label: 'Front camera')],
          value: _front,
          expand: true,
          onChanged: (v) {
            if (v != _front) _switchCamera();
          },
        ),
      UiListGroup(
        children: [
          UiSwitchTile(
            _isGlint ? 'Red view' : 'Boost bright spots',
            subtitle: _isGlint ? 'Hides other colors so reflections stand out' : 'Darkens the picture so glowing dots stand out',
            icon: Icons.contrast_rounded,
            value: _enhance,
            onChanged: (v) => setState(() => _enhance = v),
          ),
          if (_isGlint)
            UiSwitchTile(
              'Torch',
              subtitle: 'The light the lens reflects',
              icon: Icons.flashlight_on_rounded,
              value: _torch,
              onChanged: _setTorch,
            ),
        ],
      ),
      const UiGap(UiSpace.lg),
      UiListGroup(
        header: 'How to use it',
        footer: _mode.tip,
        children: [
          for (var i = 0; i < _mode.steps.length; i++)
            UiListTile('Step ${i + 1}', subtitle: _mode.steps[i], icon: Icons.chevron_right_rounded, dense: true, maxSubtitleLines: 4),
        ],
      ),
      const UiGap(UiSpace.md),
      const UiAlert(
        'Not every camera shows infrared or reflects well, and a clear view does not prove the room is clear.',
        status: UiStatus.info,
      ),
      const UiGap(UiSpace.lg),
    ];
  }

  Widget _filtered(Widget preview) {
    if (!_enhance) return preview;
    return ColorFiltered(
      colorFilter: ColorFilter.matrix(_isGlint ? _redMatrix : _boostMatrix),
      child: preview,
    );
  }
}
