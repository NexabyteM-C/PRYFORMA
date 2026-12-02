import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../app/theme/app_colors.dart';
import '../providers/manual_class.dart';
import 'manual_class_player_screen.dart';

/// Lets an athlete build a simple class of timed segments (AMRAP, EMOM, For
/// Time, intervals, rests…) and run it. Fully local — nothing is saved to the
/// box. Reached from the Clases screen.
class ManualClassBuilderScreen extends StatefulWidget {
  const ManualClassBuilderScreen({super.key});

  @override
  State<ManualClassBuilderScreen> createState() =>
      _ManualClassBuilderScreenState();
}

class _ManualClassBuilderScreenState extends State<ManualClassBuilderScreen> {
  final _titleCtrl = TextEditingController(text: 'Mi clase');
  final List<ManualSegment> _segments = [];

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  void _add(ManualSegment s) => setState(() => _segments.add(s));

  // ── Quick presets ───────────────────────────────────────────────────────────

  Future<void> _addAmrap() async {
    final m = await _askMinutes('AMRAP', 'Minutos del AMRAP', initial: 12);
    if (m != null) _add(ManualSegment(label: "AMRAP $m'", durationSeconds: m * 60));
  }

  Future<void> _addEmom() async {
    final m = await _askMinutes('EMOM', 'Minutos del EMOM', initial: 10);
    if (m != null) _add(ManualSegment(label: "EMOM $m'", durationSeconds: m * 60));
  }

  void _addForTime() {
    _add(ManualSegment(label: 'Por tiempo', durationSeconds: 0));
  }

  Future<void> _addRest() async {
    final sec = await _askMinSec('Descanso', initialMin: 1, initialSec: 0);
    if (sec != null && sec > 0) {
      _add(ManualSegment(label: 'Descanso', durationSeconds: sec));
    }
  }

  Future<void> _addIntervals() async {
    final cfg = await _askInterval();
    if (cfg == null) return;
    for (var i = 1; i <= cfg.rounds; i++) {
      _add(ManualSegment(
          label: 'Ronda $i · Trabajo', durationSeconds: cfg.workSec));
      if (cfg.restSec > 0 && i < cfg.rounds) {
        _add(ManualSegment(label: 'Ronda $i · Descanso', durationSeconds: cfg.restSec));
      }
    }
  }

  Future<void> _addCustom() async {
    final s = await _editSegment();
    if (s != null) _add(s);
  }

  Future<void> _edit(int index) async {
    final s = await _editSegment(existing: _segments[index]);
    if (s != null) setState(() => _segments[index] = s);
  }

  void _start() {
    final segs = _segments.where((s) => s.label.trim().isNotEmpty).toList();
    if (segs.isEmpty) return;
    final mc = ManualClass(
      title: _titleCtrl.text.trim().isEmpty ? 'Mi clase' : _titleCtrl.text.trim(),
      segments: segs.map((e) => e.copy()).toList(),
    );
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ManualClassPlayerScreen(manualClass: mc)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = ManualClass(title: '', segments: _segments).totalSeconds;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        iconTheme: IconThemeData(color: AppColors.textPrimary),
        title: Text(
          'Clase manual',
          style: GoogleFonts.spaceGrotesk(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  _label('Nombre de la clase'),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _titleCtrl,
                    textCapitalization: TextCapitalization.sentences,
                    style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textPrimary),
                    decoration: _decoration('Ej. Cardio en casa'),
                  ),
                  const SizedBox(height: 22),
                  _label('Agregar segmento'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _PresetChip(
                          icon: Icons.all_inclusive_rounded,
                          label: 'AMRAP',
                          onTap: _addAmrap),
                      _PresetChip(
                          icon: Icons.repeat_rounded,
                          label: 'EMOM',
                          onTap: _addEmom),
                      _PresetChip(
                          icon: Icons.timer_outlined,
                          label: 'Por tiempo',
                          onTap: _addForTime),
                      _PresetChip(
                          icon: Icons.graphic_eq_rounded,
                          label: 'Intervalos',
                          onTap: _addIntervals),
                      _PresetChip(
                          icon: Icons.self_improvement_rounded,
                          label: 'Descanso',
                          onTap: _addRest),
                      _PresetChip(
                          icon: Icons.tune_rounded,
                          label: 'Personalizado',
                          onTap: _addCustom),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      _label('Segmentos'),
                      const Spacer(),
                      if (total > 0)
                        Text(
                          'Total ${formatClock(total)}',
                          style: GoogleFonts.inter(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_segments.isEmpty)
                    _EmptySegments()
                  else
                    for (var i = 0; i < _segments.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _SegmentTile(
                          order: i + 1,
                          segment: _segments[i],
                          onEdit: () => _edit(i),
                          onDelete: () =>
                              setState(() => _segments.removeAt(i)),
                        ),
                      ),
                ],
              ),
            ),
            // Start bar.
            Container(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: SizedBox(
                height: 54,
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _segments.isEmpty ? null : _start,
                  icon: const Icon(Icons.play_arrow_rounded, size: 24),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor:
                        AppColors.primary.withValues(alpha: 0.4),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  label: Text(
                    'Iniciar clase',
                    style: GoogleFonts.inter(
                        fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Dialogs ─────────────────────────────────────────────────────────────────

  Future<int?> _askMinutes(String title, String hint, {int initial = 10}) {
    final ctrl = TextEditingController(text: '$initial');
    return showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: hint, suffixText: 'min'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () {
              final m = int.tryParse(ctrl.text.trim()) ?? 0;
              Navigator.pop(ctx, m > 0 ? m : null);
            },
            child: const Text('Agregar'),
          ),
        ],
      ),
    );
  }

  /// Returns a duration in seconds from a minutes+seconds dialog.
  Future<int?> _askMinSec(String title,
      {int initialMin = 0, int initialSec = 0}) {
    final minCtrl = TextEditingController(text: '$initialMin');
    final secCtrl = TextEditingController(text: '$initialSec');
    return showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Row(
          children: [
            Expanded(
              child: TextField(
                controller: minCtrl,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Min'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: secCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Seg'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () {
              final m = int.tryParse(minCtrl.text.trim()) ?? 0;
              final s = int.tryParse(secCtrl.text.trim()) ?? 0;
              Navigator.pop(ctx, m * 60 + s);
            },
            child: const Text('Agregar'),
          ),
        ],
      ),
    );
  }

  Future<({int rounds, int workSec, int restSec})?> _askInterval() {
    final roundsCtrl = TextEditingController(text: '8');
    final workCtrl = TextEditingController(text: '20');
    final restCtrl = TextEditingController(text: '10');
    return showDialog<({int rounds, int workSec, int restSec})>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Intervalos'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: roundsCtrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Rondas'),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: workCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                        labelText: 'Trabajo', suffixText: 's'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: restCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                        labelText: 'Descanso', suffixText: 's'),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () {
              final r = int.tryParse(roundsCtrl.text.trim()) ?? 0;
              final w = int.tryParse(workCtrl.text.trim()) ?? 0;
              final rest = int.tryParse(restCtrl.text.trim()) ?? 0;
              if (r > 0 && w > 0) {
                Navigator.pop(ctx, (rounds: r, workSec: w, restSec: rest));
              } else {
                Navigator.pop(ctx);
              }
            },
            child: const Text('Agregar'),
          ),
        ],
      ),
    );
  }

  /// Full custom segment editor (also used to edit an existing segment).
  Future<ManualSegment?> _editSegment({ManualSegment? existing}) {
    final labelCtrl =
        TextEditingController(text: existing?.label ?? '');
    final noteCtrl = TextEditingController(text: existing?.note ?? '');
    final dur = existing?.durationSeconds ?? 60;
    final minCtrl = TextEditingController(text: '${dur ~/ 60}');
    final secCtrl = TextEditingController(text: '${dur % 60}');
    bool libre = existing?.isCountUp ?? false;

    return showModalBottomSheet<ManualSegment>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setSheet) {
          final inset = MediaQuery.of(ctx).viewInsets.bottom;
          return Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + inset),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  existing == null ? 'Nuevo segmento' : 'Editar segmento',
                  style: GoogleFonts.spaceGrotesk(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: labelCtrl,
                  autofocus: existing == null,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: _decoration('Nombre (ej. WOD, Burpees, Plancha)'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Switch(
                      value: libre,
                      activeTrackColor: AppColors.primary,
                      onChanged: (v) => setSheet(() => libre = v),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'Libre (cuenta hacia arriba, sin límite)',
                        style: GoogleFonts.inter(
                            fontSize: 13, color: AppColors.textSecondary),
                      ),
                    ),
                  ],
                ),
                if (!libre) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: minCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          decoration: _decoration('Min'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: secCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          decoration: _decoration('Seg'),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  minLines: 1,
                  maxLines: 3,
                  decoration: _decoration('Nota (opcional)'),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 50,
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      final label = labelCtrl.text.trim();
                      if (label.isEmpty) return;
                      final secs = libre
                          ? 0
                          : (int.tryParse(minCtrl.text.trim()) ?? 0) * 60 +
                              (int.tryParse(secCtrl.text.trim()) ?? 0);
                      Navigator.pop(
                        ctx,
                        ManualSegment(
                          label: label,
                          durationSeconds: secs,
                          note: noteCtrl.text.trim().isEmpty
                              ? null
                              : noteCtrl.text.trim(),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(existing == null ? 'Agregar' : 'Guardar',
                        style: GoogleFonts.inter(
                            fontSize: 15, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          );
        });
      },
    );
  }

  Widget _label(String text) => Text(
        text,
        style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary),
      );

  InputDecoration _decoration(String hint) => InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: AppColors.inputBackground,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: AppColors.primary, width: 1.5),
        ),
      );
}

class _PresetChip extends StatelessWidget {
  const _PresetChip(
      {required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(label,
                  style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary)),
              const SizedBox(width: 4),
              Icon(Icons.add_rounded, size: 16, color: AppColors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _SegmentTile extends StatelessWidget {
  const _SegmentTile({
    required this.order,
    required this.segment,
    required this.onEdit,
    required this.onDelete,
  });
  final int order;
  final ManualSegment segment;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Text('$order',
              style: GoogleFonts.robotoMono(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary)),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              segment.isCountUp ? 'LIBRE' : formatClock(segment.durationSeconds),
              style: GoogleFonts.robotoMono(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(segment.label,
                    style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary)),
                if (segment.note != null && segment.note!.isNotEmpty)
                  Text(segment.note!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                          fontSize: 12, color: AppColors.textSecondary)),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.edit_outlined,
                size: 18, color: AppColors.textSecondary),
            onPressed: onEdit,
          ),
          IconButton(
            icon: Icon(Icons.close_rounded, size: 18, color: AppColors.error),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}

class _EmptySegments extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Icon(Icons.timer_outlined, size: 40, color: AppColors.textSecondary),
          const SizedBox(height: 10),
          Text(
            'Agrega segmentos con los botones de arriba.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
                fontSize: 13, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
