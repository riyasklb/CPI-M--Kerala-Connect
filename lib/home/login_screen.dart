import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../backend/backend.dart';
import '../organisation/data/org_session.dart';
import '../organisation/org_ui.dart';
import '../organisation/screens/membership_screen.dart';
import '../l10n/language_picker.dart';
import '../l10n/l10n.dart';
import 'visitor/visitor_welcome.dart';

/// Login with mobile number and a one-time code (no passwords), styled on
/// the reference design. "Explore as a visitor" opens the app without
/// logging in, through a short welcome.
///
/// Codes are sent and checked by Supabase Auth. Only numbers that belong
/// to a party member in the database can log in. For testing, the numbers
/// 9000000001 to 9000000007 are set up in Supabase with the code 123456.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.onSkip});

  /// Called by "Explore as a visitor". When null (screen opened from inside
  /// the app), it just closes the screen.
  final VoidCallback? onSkip;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const Color _red = Color(0xFFC0100F);
  static const Color _sheet = Color(0xFFF9EDEA);
  static const Color _ink = Color(0xFF1B1416);

  final _phone = TextEditingController();
  final _otp = TextEditingController();
  bool _codeSent = false;
  bool _showCode = false;
  int _resendIn = 0;
  Timer? _timer;
  String? _phoneError;
  bool _busy = false;
  String? _otpError;

  String get _digits => _phone.text.replaceAll(RegExp(r'[^0-9]'), '');

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    _otp.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (_busy) return;
    if (_digits.length != 10) {
      setState(() => _phoneError = 'Enter your 10-digit mobile number');
      return;
    }
    setState(() {
      _phoneError = null;
      _busy = true;
    });
    try {
      await Backend.sendCode(_digits);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _phoneError = Backend.loginErrorText(error);
      });
      return;
    }
    if (!mounted) return;
    _timer?.cancel();
    setState(() {
      _busy = false;
      _codeSent = true;
      _resendIn = 30;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _resendIn <= 1) {
        t.cancel();
        if (mounted) setState(() => _resendIn = 0);
        return;
      }
      setState(() => _resendIn--);
    });
    showOrgSnack(context, 'Code sent by SMS. Test numbers use 123456.');
  }

  Future<void> _login() async {
    if (_busy) return;
    if (!_codeSent) {
      await _sendCode();
      return;
    }
    final code = _otp.text.trim();
    if (code.length != 6) {
      setState(() => _otpError = 'Enter the 6-digit code');
      return;
    }
    setState(() {
      _otpError = null;
      _busy = true;
    });
    SignInResult result;
    try {
      result = await Backend.verifyCode(_digits, code);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _otpError = Backend.loginErrorText(error);
      });
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (result == SignInResult.notRegistered) {
      _notRegistered();
      return;
    }
    final name = OrgSession.instance.me.name;
    final messenger = ScaffoldMessenger.of(context);
    if (widget.onSkip == null) Navigator.of(context).pop(true);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('Welcome, $name.'),
      ));
  }

  void _notRegistered() {
    showOrgSheet<void>(
      context,
      OrgSheet(
        title: 'Number not registered',
        children: [
          const Text(
            'Only party members registered with a branch can log in. You can '
            'apply for membership, or explore the app as a visitor.\n\n'
            'Demo numbers: 9000000001 to 9000000005 (secretaries, State down '
            'to branch), 9000000006 (branch member) and 9000000007 (Kochi Area '
            'Committee member).',
            style: TextStyle(color: OrgColors.text, fontSize: 14, height: 1.45),
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop();
              _apply();
            },
            style: orgFilledButton,
            child: const Text('Apply for membership'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            style: orgOutlinedButton,
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  /// Where the visitor card was tapped: the welcome grows from there.
  Offset? _visitorTap;

  void _explore() {
    final onSkip = widget.onSkip;
    if (onSkip == null) {
      Navigator.of(context).maybePop();
      return;
    }
    FocusScope.of(context).unfocus();
    final size = MediaQuery.sizeOf(context);
    playVisitorWelcome(
      context,
      origin: _visitorTap ?? Offset(size.width / 2, size.height * 0.8),
      onEnter: onSkip,
    );
  }

  void _apply() => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const MembershipScreen()));

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final w = size.width;
    // The hero photo is 941 x 1672; its cream sheet starts about halfway.
    final heroHeight = w * 1672 / 941;
    final formTop = heroHeight * 0.52;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _sheet,
        resizeToAvoidBottomInset: true,
        body: Stack(
          children: [
            // Flag, rally and the curved sheet, fading into the background.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: heroHeight,
              child: ShaderMask(
                shaderCallback: (rect) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.0, 0.62, 0.8],
                  colors: [Colors.white, Colors.white, Colors.transparent],
                ).createShader(rect),
                blendMode: BlendMode.dstIn,
                child: Image.asset('assets/images/login_hero.jpg', fit: BoxFit.cover),
              ),
            ),
            // Party name block on the red sky.
            Positioned(
              top: top + 56,
              right: 14,
              width: w * 0.46,
              child: Column(
                children: [
                  const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'CPI(M)',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 40,
                        fontWeight: FontWeight.w700,
                        height: 1.0,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'COMMUNIST PARTY\nOF INDIA (MARXIST)',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                      letterSpacing: 1.8,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(width: 76, height: 2, color: const Color(0xFFE8231F)),
                  const SizedBox(height: 14),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'People • Progress • Equality',
                      style: GoogleFonts.libreBaskerville(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // The form, scrolling when the keyboard is open.
            Positioned.fill(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(28, formTop, 28, bottom + 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _starDivider(),
                    const SizedBox(height: 12),
                    Text(
                      'Welcome Back',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.libreBaskerville(
                        color: _ink,
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Login to continue your journey\nwith CPI(M)',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFF5B4F50),
                        fontSize: 14.5,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _field(
                      controller: _phone,
                      icon: Icons.person_rounded,
                      hint: 'Mobile Number',
                      keyboard: TextInputType.phone,
                      maxLength: 10,
                      indiaPrefix: true,
                      error: _phoneError,
                      onChanged: (_) {
                        if (_phoneError != null) setState(() => _phoneError = null);
                      },
                      trailing: TextButton(
                        onPressed: _resendIn > 0 ? null : _sendCode,
                        style: TextButton.styleFrom(
                          foregroundColor: _red,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          textStyle: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: Text(_codeSent ? 'Sent' : 'Get OTP'),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _field(
                      controller: _otp,
                      icon: Icons.lock_rounded,
                      hint: 'Enter OTP',
                      keyboard: TextInputType.number,
                      maxLength: 6,
                      obscure: !_showCode,
                      error: _otpError,
                      onChanged: (_) {
                        if (_otpError != null) setState(() => _otpError = null);
                      },
                      trailing: IconButton(
                        tooltip: tr(_showCode ? 'Hide code' : 'Show code'),
                        onPressed: () => setState(() => _showCode = !_showCode),
                        icon: Icon(
                          _showCode
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          color: const Color(0xFF4A4244),
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _codeSent && _resendIn == 0 ? _sendCode : null,
                        style: TextButton.styleFrom(
                          foregroundColor: _red,
                          disabledForegroundColor: _red.withValues(alpha: 0.45),
                          minimumSize: const Size(0, 32),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          textStyle: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: Text(
                          !_codeSent
                              ? 'We will send a 6-digit code'
                              : _resendIn > 0
                                  ? 'Resend OTP in ${_resendIn}s'
                                  : 'Resend OTP',
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    _loginButton(),
                    const SizedBox(height: 10),
                    _orDivider(),
                    const SizedBox(height: 10),
                    _visitorCard(),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'Not a member yet?',
                          style: TextStyle(color: Color(0xFF4A4244), fontSize: 13.5),
                        ),
                        TextButton(
                          onPressed: _apply,
                          style: TextButton.styleFrom(
                            foregroundColor: _red,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            textStyle: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Apply Now'),
                              SizedBox(width: 6),
                              Icon(Icons.arrow_forward_rounded, size: 18),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            // Language switch, above everything so it can be tapped.
            Positioned(
              top: top + 8,
              left: 14,
              child: const LanguageChip(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _starDivider() {
    Widget line(bool left) => Container(
          width: 62,
          height: 1.4,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: left
                  ? [_red.withValues(alpha: 0), _red]
                  : [_red, _red.withValues(alpha: 0)],
            ),
          ),
        );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        line(true),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8),
          child: Icon(Icons.star_rounded, color: _red, size: 20),
        ),
        line(false),
      ],
    );
  }

  Widget _field({
    required TextEditingController controller,
    required IconData icon,
    required String hint,
    required TextInputType keyboard,
    required int maxLength,
    required ValueChanged<String> onChanged,
    Widget? trailing,
    bool obscure = false,
    String? error,
    bool indiaPrefix = false,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(30),
      borderSide: const BorderSide(color: Color(0xFFE2D3D1), width: 1.2),
    );
    return TextField(
      controller: controller,
      keyboardType: keyboard,
      obscureText: obscure,
      maxLength: maxLength,
      inputFormatters: [
        if (indiaPrefix) const _IndianMobileFormatter() else FilteringTextInputFormatter.digitsOnly,
      ],
      onChanged: onChanged,
      style: const TextStyle(fontSize: 15.5, color: _ink, letterSpacing: 0.5),
      decoration: InputDecoration(
        hintText: tr(hint),
        hintStyle: const TextStyle(color: Color(0xFF6E6466), fontSize: 15.5),
        counterText: '',
        errorText: trn(error),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.55),
        contentPadding: const EdgeInsets.symmetric(vertical: 15),
        prefixIcon: indiaPrefix
            // Fixed country code: people type only their 10-digit number.
            ? Padding(
                padding: const EdgeInsets.only(left: 22, right: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      '+91',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(width: 1.2, height: 22, color: const Color(0xFFE2D3D1)),
                  ],
                ),
              )
            : Padding(
                padding: const EdgeInsets.only(left: 22, right: 14),
                child: Icon(icon, color: const Color(0xFF4A4244), size: 24),
              ),
        prefixIconConstraints: const BoxConstraints(minWidth: 60),
        suffixIcon: trailing == null
            ? null
            : Padding(padding: const EdgeInsets.only(right: 8), child: trailing),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: const BorderSide(color: _red, width: 1.4),
        ),
        errorBorder: border.copyWith(
          borderSide: const BorderSide(color: _red, width: 1.2),
        ),
        focusedErrorBorder: border.copyWith(
          borderSide: const BorderSide(color: _red, width: 1.4),
        ),
      ),
    );
  }

  Widget _loginButton() {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: _red.withValues(alpha: 0.35),
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _busy ? null : _login,
          borderRadius: BorderRadius.circular(30),
          child: Ink(
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFD41616), Color(0xFFA80A0A)],
              ),
            ),
            child: _busy
                ? const Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                    ),
                  )
                : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _codeSent ? 'Login' : 'Get OTP',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 10),
                const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// "Explore as a visitor": the way in without logging in.
  Widget _visitorCard() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTapDown: (d) => _visitorTap = d.globalPosition,
        onTap: _busy ? null : _explore,
        borderRadius: BorderRadius.circular(22),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: _red.withValues(alpha: 0.28), width: 1.2),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF7A0404).withValues(alpha: 0.10),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFFE02020), Color(0xFF8E0606)],
                  ),
                ),
                child: const Icon(Icons.travel_explore_rounded, color: Colors.white, size: 25),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Explore as a visitor',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'News, programmes and voter help. No login needed.',
                      style: TextStyle(color: Color(0xFF6E6466), fontSize: 12.5, height: 1.3),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const _NudgingArrow(color: _red),
            ],
          ),
        ),
      ),
    );
  }

  Widget _orDivider() {
    return const Row(
      children: [
        Expanded(child: Divider(color: Color(0xFFD9CBC9), indent: 20)),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Text('or', style: TextStyle(color: Color(0xFF5B4F50), fontSize: 14)),
        ),
        Expanded(child: Divider(color: Color(0xFFD9CBC9), endIndent: 20)),
      ],
    );
  }
}


/// Arrow in a soft red circle that nudges forward now and then, inviting
/// a tap.
class _NudgingArrow extends StatefulWidget {
  const _NudgingArrow({required this.color});

  final Color color;

  @override
  State<_NudgingArrow> createState() => _NudgingArrowState();
}

class _NudgingArrowState extends State<_NudgingArrow> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: widget.color.withValues(alpha: 0.1),
      ),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          // Two quick nudges, then a rest.
          final t = _c.value;
          final dx = t < 0.35 ? math.sin(t / 0.35 * math.pi * 2).abs() * 4 : 0.0;
          return Transform.translate(offset: Offset(dx, 0), child: child);
        },
        child: Icon(Icons.arrow_forward_rounded, color: widget.color, size: 20),
      ),
    );
  }
}

/// Keeps only the 10-digit mobile number. A pasted or autofilled number
/// that includes the country code ("+91 98470 12345", "919847012345") or a
/// leading 0 ("09847012345") is cut down to the last 10 digits.
class _IndianMobileFormatter extends TextInputFormatter {
  const _IndianMobileFormatter();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length > 10 && (digits.startsWith('91') || digits.startsWith('0'))) {
      digits = digits.substring(digits.length - 10);
    }
    if (digits == newValue.text) return newValue;
    return TextEditingValue(
      text: digits,
      selection: TextSelection.collapsed(offset: digits.length),
    );
  }
}
