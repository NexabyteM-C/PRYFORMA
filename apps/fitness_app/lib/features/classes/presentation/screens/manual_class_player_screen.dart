import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../../app/theme/app_colors.dart';
import '../providers/manual_class.dart';

/// Runs an athlete-built [ManualClass]: one timed segment at a time with a big
/// countdown/count-up timer, an end-of-countdown flash, optional auto-advance,
/// and a summary at the end. Fully local — nothing is saved to a box.
class ManualClassPlayerScreen extends StatefulWidget {
  const ManualClassPlayerScreen({super.key, required this.manualClass});
  final ManualClass manualClass;

  @override
  State<ManualClassPlayerScreen> createState() =>
      _ManualClassPlayerScreenState();
}

class _ManualClassPlayerScreenState extends State<ManualClassPlayerScreen>
    with SingleTickerProviderStateMixin {
  int _index = 0;
  int _elapsed = 0;
  bool _running = false;
  bool _finished = false;
  bool _autoAdvance = true;
  Timer? _ticker;

  final Map<int, int> _segmentSeconds = {};

  late final AnimationController _flash;
  static const _warnSeconds = 10;

  List<ManualSegment> get _segments => widget.manualClass.segments;
  ManualSegment get _current => _segments[_index];

  @override
  void initState() {
    super.initState();
    _flash = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 450));
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _flash.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  // ── Timer ─────────────────────────────────────────────────────────────────

  void _start() {
    if (_running) return;
    _ticker?.cancel();
    WakelockPlus.enable();
    setState(() => _running = true);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final dur = _current.durationSeconds;
      setState(() => _elapsed++);
      if (dur > 0 && _elapsed >= dur) {
        _elapsed = dur;
        _ticker?.cancel();
        _stopWarning();
        if (_autoAdvance && _index < _segments.length - 1) {
          _advance(autoStart: true);
        } else {
          setState(() => _running = false);
          WakelockPlus.disable();
        }
        return;
      }
      _updateWarning(dur);
    });
  }

  void _pause() {
    _ticker?.cancel();
    _stopWarning();
    WakelockPlus.disable();
    setState(() => _running = false);
  }

  void _resetTimer() {
    _ticker?.cancel();
    _stopWarning();
    WakelockPlus.disable();
    setState(() {
      _running = false;
      _elapsed = 0;
    });
  }

  void _advance({bool autoStart = false}) {
    _ticker?.cancel();
    _stopWarning();
    _segmentSeconds[_index] = _elapsed;
    if (_index >= _segments.length - 1) {
      WakelockPlus.disable();
      setState(() {
        _finished = true;
        _running = false;
      });
    } else {
      setState(() {
        _index++;
        _elapsed = 0;
        _running = false;
      });
      if (autoStart) _start();
    }
  }

  void _updateWarning(int dur) {
    final remaining = dur - _elapsed;
    final warn = _running && dur > 0 && remaining <= _warnSeconds && remaining > 0;
    if (warn) {
      if (!_flash.isAnimating) _flash.repeat(reverse: true);
    } else {
      _stopWarning();
    }
  }

  void _stopWarning() {
    if (_flash.isAnimating) _flash.stop();
    _flash.value = 0;
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          SafeArea(child: _finished ? _buildStats() : _buildPlayer()),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _flash,
                builder: (_, _) => ColoredBox(
                  color: const Color(0xFFFF2D2D)
                      .withValues(alpha: 0.32 * _flash.value),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _topBar(String subtitle) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.of(context).maybePop(),
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: AppColors.surface,
                border: Border.all(color: AppColors.border, width: 1.5),
              ),
              child: Icon(Icons.close_rounded,
                  color: AppColors.textPrimary, size: 22),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  subtitle.toUpperCase(),
                  style: GoogleFonts.inter(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.4,
                      color: AppColors.primary),
                ),
                Text(
                  widget.manualClass.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.spaceGrotesk(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayer() {
    final n = _segments.length;
    final seg = _current;
    final dur = seg.durationSeconds;
    return Column(
      children: [
        _topBar('Segmento ${_index + 1} de $n'),
        _progressBar(),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _segmentCard(seg),
                const SizedBox(height: 16),
                _timerCard(dur),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Icon(Icons.fast_forward_rounded,
                        size: 18, color: AppColors.textSecondary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Auto-avanzar al terminar el tiempo',
                        style: GoogleFonts.inter(
                            fontSize: 13, color: AppColors.textSecondary),
                      ),
                    ),
                    Switch(
                      value: _autoAdvance,
                      activeTrackColor: AppColors.primary,
                      onChanged: (v) => setState(() => _autoAdvance = v),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton.icon(
                    onPressed: () => _advance(),
                    icon: Icon(
                        _index >= n - 1
                            ? Icons.flag_rounded
                            : Icons.skip_next_rounded,
                        size: 22),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    label: Text(
                      _index >= n - 1 ? 'Finalizar clase' : 'Siguiente segmento',
                      style: GoogleFonts.inter(
                          fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _progressBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 6),
      child: Row(
        children: List.generate(_segments.length, (i) {
          final done = i < _index;
          final current = i == _index;
          return Expanded(
            child: Container(
              height: 5,
              margin: EdgeInsets.only(right: i == _segments.length - 1 ? 0 : 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                color: done
                    ? AppColors.primary
                    : current
                        ? AppColors.primary.withValues(alpha: 0.5)
                        : AppColors.border,
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _segmentCard(ManualSegment seg) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            seg.label,
            style: GoogleFonts.spaceGrotesk(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary),
          ),
          Text(
            seg.isCountUp
                ? 'Tiempo libre (cuenta hacia arriba)'
                : 'Objetivo ${formatClock(seg.durationSeconds)}',
            style: GoogleFonts.inter(
                fontSize: 13, color: AppColors.textSecondary),
          ),
          if (seg.note != null && seg.note!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(seg.note!,
                style: GoogleFonts.inter(
                    fontSize: 13.5,
                    color: AppColors.textSecondary,
                    height: 1.4)),
          ],
        ],
      ),
    );
  }

  Widget _timerCard(int dur) {
    final isCountdown = dur > 0;
    final remaining = dur - _elapsed;
    final display = isCountdown ? (remaining < 0 ? 0 : remaining) : _elapsed;
    final finishedCountdown = isCountdown && _elapsed >= dur;
    final canReset = _elapsed > 0 || _running;
    final warning = isCountdown && remaining <= _warnSeconds && remaining > 0;

    final digitColor = finishedCountdown
        ? AppColors.success
        : warning
            ? const Color(0xFFFF2D2D)
            : AppColors.primary;

    final String primaryLabel = _running
        ? 'Pausar'
        : (_elapsed > 0 && !finishedCountdown)
            ? 'Reanudar'
            : 'Iniciar';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: const Color(0xFF05060A),
        border: Border.all(color: AppColors.border, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: digitColor.withValues(alpha: warning ? 0.35 : 0.14),
            blurRadius: 26,
            spreadRadius: -4,
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            isCountdown ? 'COUNTDOWN' : 'ELAPSED',
            style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 3,
                color: Colors.white54),
          ),
          const SizedBox(height: 8),
          Text(
            formatClock(display),
            style: GoogleFonts.orbitron(
              fontSize: 64,
              fontWeight: FontWeight.w800,
              height: 1.0,
              color: digitColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (isCountdown) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: dur == 0 ? 0 : (display / dur).clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: Colors.white12,
                valueColor: AlwaysStoppedAnimation(digitColor),
              ),
            ),
          ],
          if (finishedCountdown) ...[
            const SizedBox(height: 10),
            Text('TIEMPO CUMPLIDO',
                style: GoogleFonts.spaceGrotesk(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                    color: AppColors.success)),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: finishedCountdown
                        ? null
                        : () => _running ? _pause() : _start(),
                    icon: Icon(
                        _running
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 24),
                    style: ElevatedButton.styleFrom(
                      backgroundColor:
                          _running ? Colors.white12 : AppColors.primary,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.white10,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    label: Text(primaryLabel,
                        style: GoogleFonts.inter(
                            fontSize: 15, fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                height: 52,
                width: 52,
                child: OutlinedButton(
                  onPressed: canReset ? _resetTimer : null,
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.zero,
                    foregroundColor: Colors.white,
                    disabledForegroundColor: Colors.white24,
                    side: const BorderSide(color: Colors.white24, width: 1.5),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Icon(Icons.refresh_rounded, size: 22),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStats() {
    final total = _segmentSeconds.values.fold<int>(0, (a, b) => a + b);
    final done = _segmentSeconds.length;
    return Column(
      children: [
        _topBar('Clase completada'),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    color: AppColors.surface,
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: AppColors.primaryLight,
                        ),
                        child: Icon(Icons.check_rounded,
                            size: 32, color: AppColors.primary),
                      ),
                      const SizedBox(height: 12),
                      Text('¡Clase terminada!',
                          style: GoogleFonts.spaceGrotesk(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary)),
                      const SizedBox(height: 4),
                      Text('Buen trabajo. Este es tu resumen.',
                          style: GoogleFonts.inter(
                              fontSize: 13, color: AppColors.textSecondary)),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _statTile(
                          Icons.timer_rounded, 'Tiempo total', formatClock(total)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _statTile(Icons.layers_rounded, 'Segmentos',
                          '$done/${_segments.length}'),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text('Finalizar',
                        style: GoogleFonts.inter(
                            fontSize: 15, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _statTile(IconData icon, String label, String value) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label.toUpperCase(),
                    style: GoogleFonts.inter(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: AppColors.textSecondary)),
                const SizedBox(height: 3),
                Text(value,
                    style: GoogleFonts.orbitron(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
