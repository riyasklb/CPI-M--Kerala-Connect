import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;

import '../app_environment.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';

import '../backend/backend.dart';
import '../l10n/l10n.dart';
import '../l10n/language_picker.dart';
import '../organisation/data/org_session.dart';
import '../organisation/org_ui.dart';
import '../organisation/widgets/top_toast.dart';
import 'party_style.dart';
import 'visitor/visitor_welcome.dart';

/// Login with a mobile number and an OTP, no password. The party's name on a
/// plain red panel, and one thing to do at a time: first the number, then the
/// OTP. "Explore without login" opens the app as a visitor.
///
/// OTPs are sent and checked by Supabase Auth. Only numbers that belong to a
/// party member in the database can log in. For testing, the numbers
/// 9000000001 to 9000000007 are set up in Supabase with the OTP 123456; the
/// screen mentions them only in test builds.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.onSkip});

  /// Called by "Explore without login". Null when the screen was opened from
  /// inside the app: then there is a back button instead.
  final VoidCallback? onSkip;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController();
  final _otp = TextEditingController();
  final _otpFocus = FocusNode();
  bool _otpStep = false;
  bool _busy = false;
  String? _error;
  int _resendIn = 0;
  Timer? _timer;

  /// Where "Explore" was tapped: the welcome grows from there.
  Offset? _exploreTap;

  String get _digits => _phone.text;

  @override
  void dispose() {
    _timer?.cancel();
    _otpFocus.dispose();
    _phone.dispose();
    _otp.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    if (_busy) return;
    if (_digits.length != 10) {
      setState(() => _error = 'Enter your 10-digit mobile number');
      return;
    }
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      await Backend.sendCode(_digits);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = Backend.loginErrorText(error);
      });
      return;
    }
    if (!mounted) return;
    _otp.clear();
    _timer?.cancel();
    setState(() {
      _busy = false;
      _otpStep = true;
      _resendIn = 30;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _resendIn--);
      if (_resendIn <= 0) t.cancel();
    });
    if (kDebugMode && !isProd) showOrgSnack(context, 'OTP sent. Test numbers use 123456.');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _otpFocus.requestFocus();
    });
  }

  /// Back to the number, to correct it.
  void _changeNumber() {
    _timer?.cancel();
    setState(() {
      _otpStep = false;
      _resendIn = 0;
      _otp.clear();
      _error = null;
    });
  }

  Future<void> _login() async {
    if (_busy) return;
    if (_otp.text.length != 6) {
      setState(() => _error = 'Enter the 6-digit OTP');
      return;
    }
    setState(() {
      _error = null;
      _busy = true;
    });
    SignInResult result;
    try {
      result = await Backend.verifyCode(_digits, _otp.text);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = Backend.loginErrorText(error);
      });
      // Ready to type it again.
      _otp.clear();
      _otpFocus.requestFocus();
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (result == SignInResult.notRegistered) {
      _changeNumber();
      _notRegistered();
      return;
    }
    final name = OrgSession.instance.me.name;
    if (widget.onSkip == null) Navigator.of(context).pop(true);
    showTopToast(
      'Welcome, $name.',
      title: 'Signed in',
      kind: ToastKind.success,
      icon: Icons.waving_hand_rounded,
    );
  }

  void _notRegistered() {
    showOrgSheet<void>(
      context,
      OrgSheet(
        title: 'Number not registered',
        children: [
          const Text(
            'Only party members, and DYFI and SFI members added by their unit, can log in. Ask your secretary to add your number.',
            style: TextStyle(color: OrgColors.text, fontSize: 14.5, height: 1.45),
          ),
          if (kDebugMode && !isProd) ...[
            const SizedBox(height: 12),
            const m.Text(
              'Test build: 9000000001 to 9000000005 (secretaries, State down to branch), 9000000006 (branch '
              'member), 9000000007 (Kochi Area Committee member). DYFI / SFI: 9000000101 to 9000000150 '
              '(add them as test numbers in Supabase first).',
              style: TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.4),
            ),
          ],
          const SizedBox(height: 18),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            style: orgOutlinedButton,
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _explore() {
    FocusScope.of(context).unfocus();
    final size = MediaQuery.sizeOf(context);
    playVisitorWelcome(
      context,
      origin: _exploreTap ?? Offset(size.width / 2, size.height * 0.85),
      onEnter: widget.onSkip!,
    );
  }

  @override
  Widget build(BuildContext context) {
    LanguageScope.watch(context);
    final safe = MediaQuery.paddingOf(context);
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      // Back from the OTP goes to the number first.
      child: PopScope(
        canPop: !_otpStep,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !_busy) _changeNumber();
        },
        child: Scaffold(
          backgroundColor: Pal.page,
          body: Stack(
            children: [
              CustomScrollView(
                physics: const ClampingScrollPhysics(),
                slivers: [
                  // As tall as the screen: the red panel takes whatever the
                  // form leaves, so no phone shows an empty gap.
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: _BrandPanel(back: widget.onSkip == null)),
                        Padding(
                          padding: EdgeInsets.fromLTRB(_side, typing ? 20 : 30, _side, typing ? 16 : 24 + safe.bottom),
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            layoutBuilder: (now, before) => Stack(
                              alignment: Alignment.bottomCenter,
                              children: [...before, if (now != null) now],
                            ),
                            child: AutofillGroup(
                              key: ValueKey(_otpStep),
                              child: _otpStep ? _otpForm() : _numberForm(typing),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The left and right edge of everything on the screen.
  static const double _side = 24;

  // ------------------------------------------------------------- the steps

  // Both steps are equally tall, so nothing jumps between them.
  Widget _numberForm(bool typing) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Title('Login', 'Enter your mobile number'),
          Semantics(
            label: tr('Mobile number'),
            child: TextField(
              controller: _phone,
              enabled: !_busy,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.telephoneNumberNational],
              inputFormatters: const [_IndianMobileFormatter()],
              maxLength: 10,
              onChanged: (_) => _clearError(),
              onSubmitted: (_) => _sendOtp(),
              style: _digitStyle,
              decoration: _numberBox,
            ),
          ),
          _ErrorLine(_error),
          const SizedBox(height: 12),
          _button('Get OTP', _sendOtp),
          if (widget.onSkip != null && !typing) ...[
            const SizedBox(height: 12),
            _exploreButton(),
          ],
        ],
      );

  Widget _otpForm() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Title('Enter OTP', 'Sent to +91 ${_digits.substring(0, 5)} ${_digits.substring(5)}'),
          _OtpBoxes(
            controller: _otp,
            focusNode: _otpFocus,
            enabled: !_busy,
            wrong: _error != null,
            onChanged: (v) {
              _clearError();
              if (v.length == 6) _login();
            },
          ),
          _ErrorLine(_error),
          const SizedBox(height: 12),
          _button('Login', _login),
          const SizedBox(height: 12),
          SizedBox(
            height: _controlHeight,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _link('Change number', _busy ? null : _changeNumber),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _link(_resendIn > 0 ? 'Resend OTP in ${_resendIn}s' : 'Resend OTP',
                        _resendIn > 0 || _busy ? null : _sendOtp),
                  ),
                ),
              ],
            ),
          ),
        ],
      );

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  static const _digitStyle = TextStyle(
    color: Pal.ink,
    fontSize: 19,
    fontWeight: FontWeight.w600,
    letterSpacing: 1.2,
  );

  /// Buttons do not take the app's font by themselves.
  static TextStyle _word(double size, FontWeight weight) => TextStyle(
        fontFamily: 'Inter',
        fontFamilyFallback: const ['NotoSansMalayalam'],
        fontSize: size,
        fontWeight: weight,
      );

  /// The number box, the OTP boxes and the buttons are equally tall.
  static const double _controlHeight = 56;

  InputDecoration get _numberBox {
    OutlineInputBorder edge(Color c, double w) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: c, width: w));
    final usual = edge(_error == null ? Pal.line : Pal.red, 1.2);
    return InputDecoration(
      counterText: '',
      hintText: tr('10-digit number'),
      hintStyle: const TextStyle(color: Color(0xFFA89A9A), fontSize: 16, fontWeight: FontWeight.w400, letterSpacing: 0),
      filled: true,
      fillColor: Pal.paper,
      contentPadding: const EdgeInsets.symmetric(vertical: 14),
      constraints: const BoxConstraints(minHeight: _controlHeight),
      // Fixed country code: people type only their 10 digits.
      prefixIcon: Padding(
        padding: const EdgeInsets.only(left: 18, right: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            m.Text('+91', style: _digitStyle.copyWith(color: Pal.muted, letterSpacing: 0)),
            const SizedBox(width: 12),
            Container(width: 1.2, height: 24, color: Pal.line),
          ],
        ),
      ),
      prefixIconConstraints: const BoxConstraints(minHeight: _controlHeight - 4),
      border: usual,
      enabledBorder: usual,
      disabledBorder: usual,
      focusedBorder: edge(Pal.red, 1.8),
    );
  }

  Widget _button(String label, VoidCallback onTap) => FilledButton(
        // Keeps its colour while waiting, with a spinner in place of the word.
        onPressed: _busy ? () {} : onTap,
        style: FilledButton.styleFrom(
          backgroundColor: Pal.red,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(_controlHeight),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: _word(16.5, FontWeight.w700),
        ),
        child: _busy
            ? const SizedBox(
                width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
            : Text(label),
      );

  Widget _link(String label, VoidCallback? onTap) => TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: Pal.red,
          disabledForegroundColor: Pal.muted,
          // No side padding: the words end on the same edges as the boxes.
          padding: EdgeInsets.zero,
          minimumSize: const Size(0, 48),
          textStyle: _word(14, FontWeight.w600),
        ),
        child: Text(label),
      );

  Widget _exploreButton() => Listener(
        onPointerDown: (e) => _exploreTap = e.position,
        child: OutlinedButton(
          onPressed: _busy ? null : _explore,
          style: OutlinedButton.styleFrom(
            foregroundColor: Pal.ink,
            backgroundColor: Pal.paper,
            side: const BorderSide(color: Pal.line, width: 1.2),
            minimumSize: const Size.fromHeight(_controlHeight),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            textStyle: _word(15.5, FontWeight.w600),
          ),
          child: const Text('Explore without login'),
        ),
      );
}

/// The emblem and the party's name on red, with the language on top. It takes
/// the height the form leaves; with the keyboard open the name gets smaller.
class _BrandPanel extends StatelessWidget {
  const _BrandPanel({required this.back});

  final bool back;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: top + 132),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: Pal.red,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
        ),
        child: Stack(
          children: [
            Positioned(
              left: 24,
              right: 24,
              top: top + 60,
              bottom: 20,
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  children: [
                    PartyEmblem(size: 92, color: Colors.white),
                    SizedBox(height: 20),
                    Text('CPI(M)',
                        style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w700, height: 1.05)),
                    SizedBox(height: 6),
                    Text('Kerala Connect',
                        style: TextStyle(color: Color(0xE6FFFFFF), fontSize: 17, fontWeight: FontWeight.w500)),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 20,
              top: top + 10,
              child: Row(
                children: [
                  if (back)
                    IconButton(
                      tooltip: tr('Back'),
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                    ),
                  const Spacer(),
                  const LanguageChip(fontSize: 12.5),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.title, this.line);

  final String title;
  final String line;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Pal.serif(size: 28, height: 1.15)),
            const SizedBox(height: 4),
            Text(line, style: const TextStyle(color: Pal.muted, fontSize: 14.5, height: 1.35)),
          ],
        ),
      );
}

/// What went wrong, right under the box. Takes no room when all is well.
class _ErrorLine extends StatelessWidget {
  const _ErrorLine(this.text);

  final String? text;

  @override
  Widget build(BuildContext context) => text == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.error_outline_rounded, size: 17, color: Pal.red),
                const SizedBox(width: 7),
                Expanded(child: Text(text!, style: const TextStyle(color: Pal.red, fontSize: 13.5, height: 1.3))),
              ],
            ),
          ),
        );
}

/// Six boxes for the OTP over one real text field, so typing, pasting and
/// the phone's own "fill in the code" all work.
class _OtpBoxes extends StatelessWidget {
  const _OtpBoxes({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.wrong,
    required this.onChanged,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final bool wrong;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 56,
        child: Stack(
          children: [
            ExcludeSemantics(
              child: ListenableBuilder(
                listenable: Listenable.merge([controller, focusNode]),
                builder: (context, _) => Row(
                  children: [
                    for (var i = 0; i < 6; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(child: _box(i)),
                    ],
                  ],
                ),
              ),
            ),
            Positioned.fill(
              child: Semantics(
                label: tr('Enter OTP'),
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  // Not disabled while checking: that would close the keyboard.
                  readOnly: !enabled,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  onChanged: onChanged,
                  showCursor: false,
                  style: const TextStyle(color: Colors.transparent, fontSize: 24),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ),
          ],
        ),
      );

  Widget _box(int i) {
    final text = controller.text;
    final here = focusNode.hasFocus && i == text.length.clamp(0, 5);
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Pal.paper,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: wrong || here ? Pal.red : Pal.line, width: here ? 1.8 : 1.2),
      ),
      child: FittedBox(
        child: m.Text(
          i < text.length ? text[i] : '',
          style: const TextStyle(color: Pal.ink, fontSize: 23, fontWeight: FontWeight.w700),
        ),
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
