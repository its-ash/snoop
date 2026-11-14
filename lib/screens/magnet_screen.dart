import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:theme/theme.dart';

import '../core/field_math.dart';
import '../core/tone_mapping.dart';
import '../core/verdict.dart';
import '../platform/device_channel.dart';
import '../services.dart';
import '../settings/settings_store.dart';
import '../widgets/deviation_meter.dart';
import '../widgets/verdict_pill.dart';

/// Check 4: a magnetometer deviation meter with tone and vibration, to find
/// electronics (magnets, motors, speakers, steel parts) behind mirrors, smoke
/// detectors, clocks and chargers.
class MagnetScreen extends StatefulWidget {
  const MagnetScreen({super.key, required this.services});

  final Services services;

  @override
  State<MagnetScreen> createState() => _MagnetScreenState();
}

class _MagnetScreenState extends State<MagnetScreen> with WidgetsBindingObserver {
  static const _uiIntervalMs = 40;

  late final DetectorEngine _engine;
  final _clock = Stopwatch()..start();
  StreamSubscription<FieldSample>? _sub;
  Object? _error;

  Reading _reading = Reading.idle;
  int _lastUiMs = -1000;
  int _lastVibeMs = -1000;
  int _readyAtMs = -1;
  double _peak = 0;
  FeedbackParams _tone = FeedbackParams.silent;
  bool _toneOn = false;

  Device get _device => widget.services.device;
  SettingsStore get _settings => widget.services.settings;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _engine = DetectorEngine(sensitivity: _settings.sensitivity, autoRezero: _settings.autoRezero);
    _settings.addListener(_onSettings);
    _device.keepScreenOn(true);
    _subscribe();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _settings.removeListener(_onSettings);
    _sub?.cancel();
    _stopTone();
    _device.keepScreenOn(false);
    super.dispose();
  }

  void _subscribe() {
    _sub?.cancel();
    _error = null;
    _sub = _device.field().listen(
      _onSample,
      onError: (Object e) {
        if (mounted) setState(() => _error = e);
      },
      cancelOnError: true,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _sub?.cancel();
      _sub = null;
      _stopTone();
    } else if (state == AppLifecycleState.resumed && _sub == null && _error == null) {
      _subscribe();
    }
  }

  void _onSettings() {
    _engine.sensitivity = _settings.sensitivity;
    _engine.autoRezero = _settings.autoRezero;
    if (!_settings.sound) _stopTone();
    if (mounted) setState(() {});
  }

  void _onSample(FieldSample s) {
    final now = _clock.elapsedMilliseconds;
    final r = _engine.feed(s.field, now);
    final phaseChanged = r.phase != _reading.phase;
    if (phaseChanged && r.phase == DetectorPhase.ready) _readyAtMs = now;
    if (r.phase == DetectorPhase.ready) _peak = math.max(_peak, r.deviation);
    if (!phaseChanged && now - _lastUiMs < _uiIntervalMs) return;
    _lastUiMs = now;
    _updateFeedback(r, now);
    if (mounted) setState(() => _reading = r);
  }

  void _updateFeedback(Reading r, int now) {
    final s = _engine.sensitivity;
    final fb = r.phase == DetectorPhase.ready && r.detected
        ? feedbackFor(deviation: math.max(r.deviation, s.threshold), threshold: s.threshold, fullScale: s.fullScale)
        : FeedbackParams.silent;

    if (_settings.sound && fb.active) {
      if (fb != _tone || !_toneOn) {
        _tone = fb;
        _toneOn = true;
        _device.setTone(fb);
      }
    } else {
      _stopTone();
    }
    if (_settings.vibration && fb.active && now - _lastVibeMs >= vibrationPeriodMs(fb)) {
      _lastVibeMs = now;
      _device.vibrate(40);
    }
  }

  void _stopTone() {
    if (!_toneOn) return;
    _toneOn = false;
    _tone = FeedbackParams.silent;
    _device.stopTone();
  }

  void _zero() {
    _engine.zero();
    _stopTone();
    _peak = 0;
    setState(() => _reading = const Reading(
          phase: DetectorPhase.calibrating,
          magnitude: 0,
          deviation: 0,
          level: 0,
          detected: false,
          calibrationProgress: 0,
          unsteady: false,
        ));
  }

  void _commit() {
    if (_readyAtMs < 0) return;
    final threshold = _engine.sensitivity.threshold;
    final seconds = (_clock.elapsedMilliseconds - _readyAtMs) ~/ 1000;
    final ScanSummary s;
    if (_peak >= threshold) {
      s = ScanSummary(Verdict.review, 'Magnetic source found (peak ${_peak.toStringAsFixed(0)} µT)');
    } else if (seconds >= 20) {
      s = ScanSummary(Verdict.clear, 'No magnetic source in $seconds s of sweeping');
    } else {
      s = ScanSummary.none;
    }
    widget.services.results.set(ScanKind.magnet, s);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _commit();
      },
      child: UiScaffold(
        appBar: const UiAppBar(title: 'Magnet sweep', back: true),
        scrollable: _error == null,
        body: _error != null ? _unavailable() : _body(context),
      ),
    );
  }

  Widget _unavailable() {
    final message = _error is SensorUnavailable ? (_error as SensorUnavailable).message : 'The sensor could not be read.';
    return Center(
      child: UiEmptyState(
        icon: Icons.sensors_off_rounded,
        title: 'No magnetometer',
        message: '$message The magnet sweep needs the magnetic field sensor, so skip this check on this phone.',
      ),
    );
  }

  Widget _status() {
    final r = _reading;
    switch (r.phase) {
      case DetectorPhase.needsZero:
        return const UiAlert(
          'Hold the phone still, a little away from the object you want to check, then tap Zero.',
          title: 'Set the zero point first',
        );
      case DetectorPhase.calibrating:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            UiProgressBar(r.calibrationProgress, label: 'Calibrating, hold still'),
            if (r.unsteady) ...[
              const UiGap(UiSpace.sm),
              const UiAlert('The phone moved. Keep it still.', status: UiStatus.warning),
            ],
          ],
        );
      case DetectorPhase.ready:
        if (r.unsteady) {
          return const UiAlert(
            'The phone was moving while zeroing, so results may be off. Tap Zero again.',
            status: UiStatus.warning,
          );
        }
        return const SizedBox.shrink();
    }
  }

  Widget _body(BuildContext context) {
    final r = _reading;
    final ready = r.phase == DetectorPhase.ready;
    final busy = r.phase == DetectorPhase.calibrating;
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DeviationMeter(reading: r, sensitivity: _settings.sensitivity),
          const UiGap(UiSpace.md),
          _status(),
          if (r.phase != DetectorPhase.ready || r.unsteady) const UiGap(UiSpace.md),
          UiButton(
            ready ? 'Zero again' : 'Zero',
            icon: Icons.adjust_rounded,
            expand: true,
            loading: busy,
            onPressed: busy ? null : _zero,
          ),
          const UiGap(UiSpace.lg),
          UiSegmentedControl<Sensitivity>(
            [for (final s in Sensitivity.values) UiSegment(s, label: s.label)],
            value: _settings.sensitivity,
            expand: true,
            onChanged: _settings.setSensitivity,
          ),
          const UiGap(UiSpace.xs),
          const Hint('Sensitivity. High finds small or distant sources but also reacts to hand movement.'),
          const UiGap(UiSpace.lg),
          UiListGroup(
            header: 'Readings',
            children: [
              UiKeyValue('Field strength', r.magnitude > 0 ? '${r.magnitude.toStringAsFixed(1)} µT' : '--'),
              UiKeyValue('Peak deviation', ready ? '${_peak.toStringAsFixed(1)} µT' : '--'),
            ],
          ),
          const UiGap(UiSpace.lg),
          UiListGroup(
            header: 'Feedback',
            children: [
              UiSwitchTile(
                'Sound',
                subtitle: 'Pitch and beep rate rise as you get closer',
                icon: Icons.volume_up_rounded,
                value: _settings.sound,
                onChanged: _settings.setSound,
              ),
              UiSwitchTile(
                'Vibration',
                subtitle: 'Pulses faster near a source',
                icon: Icons.vibration_rounded,
                value: _settings.vibration,
                onChanged: _settings.setVibration,
              ),
            ],
          ),
          const UiGap(UiSpace.lg),
          const UiListGroup(
            header: 'How to use it',
            children: [
              UiListTile(
                '1. Zero in an empty spot',
                subtitle: 'Hold the phone in the middle of the room, away from electronics, then tap Zero.',
                icon: Icons.chevron_right_rounded,
                dense: true,
                maxSubtitleLines: 3,
              ),
              UiListTile(
                '2. Sweep slowly',
                subtitle: 'Move the top edge of the phone across mirrors, smoke detectors, clocks, chargers and vents, '
                    'a few centimetres away. Keep the angle steady.',
                icon: Icons.chevron_right_rounded,
                dense: true,
                maxSubtitleLines: 4,
              ),
              UiListTile(
                '3. Compare',
                subtitle: 'Most electronics make a small bump. A strong bump from a plain object, '
                    'or behind a mirror, is worth a closer look.',
                icon: Icons.chevron_right_rounded,
                dense: true,
                maxSubtitleLines: 3,
              ),
            ],
          ),
          const UiGap(UiSpace.md),
          const UiAlert(
            'Magnets, speakers, motors and steel all show up, and a small camera may show nothing. '
            'A reading is a reason to look, not proof.',
            status: UiStatus.info,
          ),
          const UiGap(UiSpace.lg),
        ],
      ),
    );
  }
}
