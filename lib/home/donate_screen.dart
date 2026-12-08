import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../organisation/org_ui.dart';
import '../organisation/utils/org_format.dart';
import '../organisation/widgets/form_widgets.dart';
import '../l10n/l10n.dart';

/// Contribution to a Party fund. The payment step is not connected yet:
/// once a payment gateway is set up, "Donate" hands over to UPI / card.
class DonateScreen extends StatefulWidget {
  const DonateScreen({super.key});

  @override
  State<DonateScreen> createState() => _DonateScreenState();
}

enum _Fund {
  
  party('Party fund', 'Day-to-day work', Icons.flag_rounded),
  relief('Relief fund', 'Floods & disasters', Icons.volunteer_activism_rounded),
  election('Election fund', 'Campaigns', Icons.how_to_vote_rounded);

  const _Fund(this.label, this.about, this.icon);

  final String label;
  final String about;
  final IconData icon;
}

enum _PayWith {
  upi('UPI', 'GPay, PhonePe, Paytm', Icons.qr_code_rounded),
  card('Card', 'Debit or credit', Icons.credit_card_rounded),
  netBanking('Net banking', 'All major banks', Icons.account_balance_rounded);

  const _PayWith(this.label, this.about, this.icon);

  final String label;
  final String about;
  final IconData icon;
}

/// Above this the party reports the contribution, with the donor's name
/// and address, to the Election Commission.
const int _reportedAbove = 20000;

class _DonateScreenState extends State<DonateScreen> {
  static const List<int> _presets = [100, 500, 1000, 2000, 5000];

  _Fund _fund = _Fund.party;
  _PayWith _payWith = _PayWith.upi;
  int? _preset = 500;
  final _other = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _pan = TextEditingController();
  final _address = TextEditingController();
  bool _declared = false;
  final Map<String, String> _errors = {};

  int get _amount => _preset ?? int.tryParse(_other.text.trim()) ?? 0;
  bool get _reported => _amount > _reportedAbove;
  String get _digits => _phone.text.replaceAll(RegExp(r'[^0-9]'), '');

  bool get _ready =>
      _amount >= 10 &&
      _name.text.trim().isNotEmpty &&
      _digits.length == 10 &&
      (!_reported || (_pan.text.trim().length == 10 && _address.text.trim().isNotEmpty)) &&
      _declared;

  @override
  void initState() {
    super.initState();
    for (final c in [_other, _name, _phone, _pan, _address]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_other, _name, _phone, _email, _pan, _address]) {
      c.dispose();
    }
    super.dispose();
  }

  void _donate() {
    final errors = <String, String>{};
    if (_amount < 10) errors['amount'] = 'Enter an amount of ₹10 or more';
    if (_name.text.trim().isEmpty) errors['name'] = 'Enter your name';
    if (_digits.length != 10) errors['phone'] = 'Enter a 10-digit mobile number';
    final email = _email.text.trim();
    if (email.isNotEmpty && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      errors['email'] = 'Check the email address';
    }
    final pan = _pan.text.trim().toUpperCase();
    if (pan.isNotEmpty && !RegExp(r'^[A-Z]{5}[0-9]{4}[A-Z]$').hasMatch(pan)) {
      errors['pan'] = 'PAN looks like ABCDE1234F';
    } else if (pan.isEmpty && _reported) {
      errors['pan'] = 'PAN is needed for contributions above ₹20,000';
    }
    if (_reported && _address.text.trim().isEmpty) {
      errors['address'] = 'Address is needed for contributions above ₹20,000';
    }
    if (!_declared) errors['declared'] = 'Please confirm to continue';
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
    });
    if (errors.isNotEmpty) {
      showOrgSnack(context, 'Please complete the highlighted fields.');
      return;
    }
    _review();
  }

  void _review() {
    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 110,
                child: Text(label, style: const TextStyle(color: OrgColors.muted, fontSize: 13)),
              ),
              Expanded(
                child: Text(
                  value,
                  style: const TextStyle(color: OrgColors.text, fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        );
    showOrgSheet<void>(
      context,
      OrgSheet(
        title: 'Review your contribution',
        children: [
          Center(
            child: Column(
              children: [
                Text(
                  '₹${formatIndian(_amount)}',
                  style: const TextStyle(color: OrgColors.brandRed, fontSize: 38, fontWeight: FontWeight.w800),
                ),
                Text(tr(_fund.label), style: const TextStyle(color: OrgColors.muted, fontSize: 13)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Divider(color: OrgColors.line),
          row(tr('Name'), _name.text.trim()),
          row(tr('Mobile'), '+91 $_digits'),
          if (_email.text.trim().isNotEmpty) row(tr('Receipt to'), _email.text.trim()),
          if (_pan.text.trim().isNotEmpty) row('PAN', _pan.text.trim().toUpperCase()),
          row(tr('Pay with'), tr(_payWith.label)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: OrgColors.warning.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: OrgColors.warning.withValues(alpha: 0.3)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, color: OrgColors.warning, size: 18),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Online payment is not connected yet, so no money is taken. Once the '
                    'party’s payment gateway is set up, this step opens your payment app '
                    'and then shows your receipt.',
                    style: TextStyle(color: OrgColors.text, fontSize: 12.5, height: 1.45),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SendButton(
            label: 'OK',
            icon: Icons.check_rounded,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: OrgColors.background,
        body: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            _Header(top: top),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FormCard(
                    icon: Icons.savings_rounded,
                    title: 'Contribute to',
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final f in _Fund.values) ...[
                            if (f != _Fund.party) const SizedBox(width: 8),
                            Expanded(
                              child: SelectTile(
                                icon: f.icon,
                                label: f.label,
                                subtitle: f.about,
                                selected: _fund == f,
                                onTap: () => setState(() => _fund = f),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                  FormCard(
                    icon: Icons.currency_rupee_rounded,
                    title: 'Amount',
                    children: [
                      // The chosen amount, large.
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          color: OrgColors.brandRed.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          children: [
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 200),
                              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                              child: Text(
                                _amount > 0 ? '₹${formatIndian(_amount)}' : '₹ —',
                                key: ValueKey(_amount),
                                style: const TextStyle(
                                  color: OrgColors.brandRed,
                                  fontSize: 36,
                                  fontWeight: FontWeight.w800,
                                  height: 1.1,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'to the ${_fund.label.toLowerCase()}',
                              style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      GridView.count(
                        crossAxisCount: 3,
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 2.5,
                        children: [
                          for (final p in _presets)
                            _AmountTile(
                              text: '₹${formatIndian(p)}',
                              selected: _preset == p,
                              onTap: () => setState(() {
                                _preset = p;
                                _errors.remove('amount');
                              }),
                            ),
                          _AmountTile(
                            text: 'Other',
                            selected: _preset == null,
                            onTap: () => setState(() => _preset = null),
                          ),
                        ],
                      ),
                      if (_preset == null) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _other,
                          autofocus: true,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(7),
                          ],
                          decoration: orgInput('Amount in ₹', icon: Icons.currency_rupee_rounded)
                              .copyWith(errorText: trn(_errors['amount'])),
                        ),
                      ] else if (_errors['amount'] != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            _errors['amount']!,
                            style: const TextStyle(color: OrgColors.brandRed, fontSize: 12),
                          ),
                        ),
                      if (_reported)
                        const FormNote(
                          icon: Icons.account_balance_outlined,
                          text: 'Contributions above ₹20,000 are reported to the Election '
                              'Commission with your name and address, so we need your PAN '
                              'and address below.',
                        ),
                    ],
                  ),
                  FormCard(
                    icon: Icons.person_rounded,
                    title: 'Your details',
                    subtitle: 'For your receipt',
                    children: [
                      TextField(
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        decoration: orgInput('Full name', icon: Icons.person_outline_rounded)
                            .copyWith(errorText: trn(_errors['name'])),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(10),
                        ],
                        decoration: orgInput('Mobile number', icon: Icons.phone_outlined)
                            .copyWith(errorText: trn(_errors['phone']), prefixText: '+91 '),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        decoration: orgInput('Email for receipt (optional)', icon: Icons.mail_outline_rounded)
                            .copyWith(errorText: trn(_errors['email'])),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _pan,
                        textCapitalization: TextCapitalization.characters,
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
                          LengthLimitingTextInputFormatter(10),
                        ],
                        decoration: orgInput(
                          _reported ? 'PAN' : 'PAN (optional)',
                          hint: 'ABCDE1234F',
                          icon: Icons.badge_outlined,
                        ).copyWith(errorText: trn(_errors['pan'])),
                      ),
                      if (_reported) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _address,
                          minLines: 2,
                          maxLines: 3,
                          textCapitalization: TextCapitalization.words,
                          decoration: orgInput('Address', icon: Icons.home_outlined)
                              .copyWith(errorText: trn(_errors['address']), alignLabelWithHint: true),
                        ),
                      ],
                      const FormNote(
                        icon: Icons.receipt_long_outlined,
                        text: 'With your PAN on the receipt you can claim a tax deduction under '
                            'Section 80GGC (old tax regime only).',
                      ),
                    ],
                  ),
                  FormCard(
                    icon: Icons.payments_rounded,
                    title: 'Pay with',
                    subtitle: 'No cash: every contribution goes through a bank',
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final p in _PayWith.values) ...[
                            if (p != _PayWith.upi) const SizedBox(width: 8),
                            Expanded(
                              child: SelectTile(
                                icon: p.icon,
                                label: p.label,
                                subtitle: p.about,
                                selected: _payWith == p,
                                onTap: () => setState(() => _payWith = p),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                  ConsentTile(
                    value: _declared,
                    error: trn(_errors['declared']),
                    text: 'I am a citizen of India and this contribution is from my own funds.',
                    onChanged: (v) => setState(() {
                      _declared = v;
                      _errors.remove('declared');
                    }),
                  ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: SendButton(
            label: _amount > 0 ? 'Donate ₹${formatIndian(_amount)}' : 'Donate',
            icon: Icons.favorite_rounded,
            ready: _ready,
            onPressed: _donate,
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.top});

  final double top;

  @override
  Widget build(BuildContext context) {
    Widget chip(IconData icon, String text) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: const Color(0xFFFFD27A)),
              const SizedBox(width: 5),
              Text(text, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600)),
            ],
          ),
        );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF5D0000), Color(0xFF8E0606), Color(0xFFB80A0A)],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -30,
            bottom: -40,
            child: Opacity(
              opacity: 0.12,
              child: Image.asset('assets/images/cpim_emblem.png', width: 190),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(4, top + 2, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconButton(
                  tooltip: tr('Back'),
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withValues(alpha: 0.15),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
                            ),
                            child: const Icon(Icons.favorite_rounded, color: Colors.white),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Donate',
                                  style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  'Support the Party’s work among the people of Kerala.',
                                  style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.35),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          chip(Icons.account_balance_rounded, 'Bank & UPI only'),
                          chip(Icons.flag_rounded, 'Indian citizens'),
                          chip(Icons.receipt_long_rounded, 'Tax benefit (80GGC)'),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AmountTile extends StatelessWidget {
  const _AmountTile({required this.text, required this.selected, required this.onTap});

  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: selected
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFD41616), Color(0xFFA80A0A)],
                )
              : null,
          color: selected ? null : const Color(0xFFFCF8F8),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? Colors.transparent : OrgColors.line),
          boxShadow: [
            if (selected)
              BoxShadow(
                color: OrgColors.brandRed.withValues(alpha: 0.3),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
          ],
        ),
        child: Text(
          text,
          style: TextStyle(
            color: selected ? Colors.white : OrgColors.text,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
