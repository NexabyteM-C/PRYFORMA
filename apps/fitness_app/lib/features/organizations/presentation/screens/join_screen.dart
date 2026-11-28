import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/networking/supabase_client.dart';
import '../../../../core/widgets/pryforma_logo.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../organizations/presentation/providers/membership_provider.dart';
import '../providers/organization_provider.dart';

const _joinRoleLabels = <String, String>{
  'visitor': 'Visitante',
  'athlete': 'Atleta',
  'coach': 'Coach',
  'box_admin': 'Admin de box',
  'box_owner': 'Propietario',
  'superadmin': 'Superadmin',
};

/// Public landing page reached by scanning a box invitation QR
/// (`<web>/#/join/<token>`). Validates the invitation, lets a brand-new athlete
/// create an account (or sign in), and associates them with the box in one
/// flow. Works identically on web, Android and iOS because the QR encodes an
/// https URL that opens the deployed web app in any device's browser.
class JoinScreen extends ConsumerStatefulWidget {
  const JoinScreen({super.key, required this.token});
  final String token;

  @override
  ConsumerState<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends ConsumerState<JoinScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  bool _loginMode = false; // false = crear cuenta, true = iniciar sesión
  bool _obscure = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  bool get _loggedIn => ref.read(supabaseProvider).auth.currentUser != null;

  /// Associates the current (already authenticated) user with the box and
  /// routes into the app.
  Future<void> _joinAndEnter() async {
    try {
      await ref.read(organizationDatasourceProvider).join(widget.token);
      ref.invalidate(myMembershipsProvider);
      ref.invalidate(myOrganizationsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('¡Listo! Ya eres parte del box.'),
          backgroundColor: AppColors.success,
        ),
      );
      context.go('/athlete/home');
    } catch (e) {
      if (mounted) {
        setState(() => _error =
            'No se pudo completar la asociación al box. El código pudo haber expirado o ya fue usado.');
      }
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = ref.read(authStateProvider.notifier);
    if (_loginMode) {
      await auth.login(
        email: _email.text.trim(),
        password: _password.text,
      );
    } else {
      await auth.register(
        email: _email.text.trim(),
        password: _password.text,
        displayName: _name.text.trim(),
      );
    }
    if (!mounted) return;
    final state = ref.read(authStateProvider);
    if (state.hasError) {
      setState(() {
        _busy = false;
        _error = state.error.toString();
      });
      return;
    }
    // A successful sign-up may still require e-mail confirmation (no session).
    if (!_loggedIn) {
      setState(() {
        _busy = false;
        _error = _loginMode
            ? 'No se pudo iniciar sesión. Verifica tus datos.'
            : 'Tu cuenta fue creada. Revisa tu correo para confirmarla y luego inicia sesión para unirte al box.';
        _loginMode = true;
      });
      return;
    }
    await _joinAndEnter();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final invite = ref.watch(invitationInfoProvider(widget.token));
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: invite.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(48),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (e, _) => _InvalidCard(
                  message:
                      'No pudimos verificar la invitación. Revisa tu conexión e inténtalo de nuevo.',
                ),
                data: (inv) => _buildForInvitation(inv),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildForInvitation(Map<String, dynamic>? inv) {
    if (inv == null) {
      return const _InvalidCard(
        message:
            'Esta invitación no existe. Pídele a tu box que genere un nuevo código.',
      );
    }
    final status = inv['status'] as String? ?? 'pending';
    final expiresAt = DateTime.tryParse(inv['expires_at'] as String? ?? '');
    final expired =
        expiresAt != null && expiresAt.isBefore(DateTime.now());
    if (status != 'pending') {
      return const _InvalidCard(
        message:
            'Esta invitación ya fue utilizada. Pídele a tu box un nuevo código.',
      );
    }
    if (expired) {
      return const _InvalidCard(
        message:
            'Esta invitación expiró. Pídele a tu box que genere un nuevo código.',
      );
    }

    final org = inv['organization'] as Map<String, dynamic>?;
    final boxName = org?['name'] as String? ?? 'tu box';
    final role = inv['role'] as String? ?? 'athlete';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(child: PryformaLogo(markHeight: 30, showTagline: false)),
        const SizedBox(height: 28),
        _BoxInviteHeader(boxName: boxName, role: role),
        const SizedBox(height: 24),
        if (_loggedIn)
          _buildLoggedInJoin(boxName)
        else
          _buildAuthForm(boxName),
      ],
    );
  }

  Widget _buildLoggedInJoin(String boxName) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) ...[
          _ErrorBanner(_error!),
          const SizedBox(height: 16),
        ],
        SizedBox(
          height: 50,
          child: ElevatedButton(
            onPressed: _busy
                ? null
                : () async {
                    setState(() => _busy = true);
                    await _joinAndEnter();
                    if (mounted) setState(() => _busy = false);
                  },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              elevation: 0,
            ),
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : Text(
                    'Unirme a $boxName',
                    style: GoogleFonts.inter(
                        fontSize: 15, fontWeight: FontWeight.w700),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildAuthForm(String boxName) {
    final fieldStyle = GoogleFonts.inter(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      color: AppColors.textPrimary,
    );
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Toggle crear cuenta / iniciar sesión
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.inputBackground,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                _segment('Crear cuenta', !_loginMode,
                    () => setState(() => _loginMode = false)),
                _segment('Ya tengo cuenta', _loginMode,
                    () => setState(() => _loginMode = true)),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (!_loginMode) ...[
            _label('Nombre completo'),
            const SizedBox(height: 6),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              style: fieldStyle,
              validator: (v) => (!_loginMode && (v == null || v.trim().isEmpty))
                  ? 'Ingresa tu nombre'
                  : null,
              decoration: _dec('Tu nombre', Icons.person_outline_rounded),
            ),
            const SizedBox(height: 16),
          ],
          _label('Correo electrónico'),
          const SizedBox(height: 6),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            textInputAction: TextInputAction.next,
            style: fieldStyle,
            validator: (v) {
              if (v == null || v.trim().isEmpty) return 'Ingresa tu correo';
              if (!v.contains('@')) return 'Correo no válido';
              return null;
            },
            decoration: _dec('nombre@correo.com', Icons.mail_outline_rounded),
          ),
          const SizedBox(height: 16),
          _label('Contraseña'),
          const SizedBox(height: 6),
          TextFormField(
            controller: _password,
            obscureText: _obscure,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _busy ? null : _submit(),
            style: fieldStyle,
            validator: (v) {
              if (v == null || v.isEmpty) return 'Ingresa tu contraseña';
              if (!_loginMode && v.length < 6) return 'Mínimo 6 caracteres';
              return null;
            },
            decoration: _dec(
              _loginMode ? 'Tu contraseña' : 'Mínimo 6 caracteres',
              Icons.lock_outline_rounded,
              suffix: IconButton(
                icon: Icon(
                  _obscure
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
          const SizedBox(height: 20),
          if (_error != null) ...[
            _ErrorBanner(_error!),
            const SizedBox(height: 16),
          ],
          SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: _busy ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : Text(
                      _loginMode
                          ? 'Entrar y unirme al box'
                          : 'Crear cuenta y unirme',
                      style: GoogleFonts.inter(
                          fontSize: 15, fontWeight: FontWeight.w700),
                    ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Al unirte, tu historial de entrenamiento sigue siendo tuyo. '
            'Podrás usar la misma cuenta en la app de Android, iPhone y web.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
                fontSize: 12, color: AppColors.textSecondary, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _segment(String label, bool selected, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: _busy ? null : onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? AppColors.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: selected
                ? [
                    BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 6,
                        offset: const Offset(0, 2))
                  ]
                : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected ? AppColors.primary : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(String text) => Text(
        text,
        style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: AppColors.textSecondary),
      );

  InputDecoration _dec(String hint, IconData icon, {Widget? suffix}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.inter(
          fontSize: 14, color: AppColors.textSecondary.withValues(alpha: 0.6)),
      prefixIcon: Icon(icon, size: 20, color: AppColors.textSecondary),
      suffixIcon: suffix,
      filled: true,
      fillColor: AppColors.inputBackground,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.border)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.border)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.primary, width: 2)),
    );
  }
}

class _BoxInviteHeader extends StatelessWidget {
  const _BoxInviteHeader({required this.boxName, required this.role});
  final String boxName;
  final String role;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
      ),
      child: Column(
        children: [
          Icon(Icons.fitness_center_rounded,
              size: 32, color: AppColors.primaryDark),
          const SizedBox(height: 12),
          Text(
            'Te invitaron a unirte a',
            style: GoogleFonts.inter(
                fontSize: 13, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            boxName,
            textAlign: TextAlign.center,
            style: GoogleFonts.spaceGrotesk(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              'Rol: ${_joinRoleLabels[role] ?? role}',
              style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryDark),
            ),
          ),
        ],
      ),
    );
  }
}

class _InvalidCard extends StatelessWidget {
  const _InvalidCard({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(child: PryformaLogo(markHeight: 30, showTagline: false)),
        const SizedBox(height: 32),
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              Icon(Icons.link_off_rounded,
                  size: 40, color: AppColors.textSecondary),
              const SizedBox(height: 16),
              Text(
                'Invitación no válida',
                style: GoogleFonts.spaceGrotesk(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    height: 1.4),
              ),
              const SizedBox(height: 20),
              TextButton(
                onPressed: () => context.go('/auth/login'),
                child: const Text('Ir a iniciar sesión'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner(this.message);
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 18, color: AppColors.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppColors.error,
                  height: 1.3),
            ),
          ),
        ],
      ),
    );
  }
}
