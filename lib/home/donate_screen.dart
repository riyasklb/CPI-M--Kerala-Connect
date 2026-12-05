import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../organisation/org_ui.dart';
import '../organisation/utils/org_format.dart';
import '../l10n/l10n.dart';

/// Contribution to a Party fund. The payment step is not connected yet:
/// once a payment gateway is set up, "Donate" hands over to UPI / card.
class DonateScreen extends StatefulWidget {
  const DonateScreen({super.key});

  @override
  State<DonateScreen> createState() => _DonateScreenState();
}

enum _Fund {
  party('Party fund', Icons.flag_rounded),
  relief('Relief fund', Icons.volunteer_activism_rounded),
  election('Election fund', Icons.how_to_vote_rounded);

  const _Fund(this.label, this.icon);

  final String label;
  final IconData icon;
}

enum _PayWith {
  upi('UPI', Icons.qr_code_rounded),
  card('Card', Icons.credit_card_rounded),
  netBanking('Net banking', Icons.account_balance_rounded);

  const _PayWith(this.label, this.icon);

  final String label;
  final IconData icon;
}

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
  bool _declared = false;
  final Map<String, String> _errors = {};

  int get _amount => _preset ?? int.tryParse(_other.text.trim()) ?? 0;

  @override
  void dispose() {
    for (final c in [_other, _name, _phone, _email, _pan]) {
      c.dispose();
    }
    super.dispose();
  }

  void _donate() {
    final errors = <String, String>{};
    if (_amount < 10) errors['amount'] = 'Enter an amount of ₹10 or more';
    if (_name.text.trim().isEmpty) errors['name'] = 'Enter your name';
    if (_phone.text.replaceAll(RegExp(r'[^0-9]'), '').length < 10) {
      errors['phone'] = 'Enter a 10-digit mobile number';
    }
    final pan = _pan.text.trim().toUpperCase();
    if (pan.isNotEmpty && !RegExp(r'^[A-Z]{5}[0-9]{4}[A-Z]$').hasMatch(pan)) {
      errors['pan'] = 'PAN looks like ABCDE1234F';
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
    showOrgSheet<void>(
      context,
      OrgSheet(
        title: 'Payment not connected yet',
        children: [
          Text(
            'In the live app this step opens ${_payWith.label} to pay '
            '₹${formatIndian(_amount)} to the ${_fund.label.toLowerCase()}, and '
            'then shows your receipt. No money has been taken.',
            style: const TextStyle(color: OrgColors.text, fontSize: 14, height: 1.45),
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            style: orgFilledButton,
            child: const Text('OK'),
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
          padding: EdgeInsets.zero,
          children: [
            Container(
              decoration: const BoxDecoration(
                gradient: OrgColors.header,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
              ),
              padding: EdgeInsets.fromLTRB(4, top + 2, 20, 22),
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
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.15),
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
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'Support the Party’s work among the people of Kerala.',
                                style: TextStyle(color: Colors.white70, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _Label('Contribute to'),
                  Row(
                    children: [
                      for (final f in _Fund.values) ...[
                        if (f != _Fund.party) const SizedBox(width: 8),
                        Expanded(
                          child: _SelectTile(
                            icon: f.icon,
                            label: f.label,
                            selected: _fund == f,
                            onTap: () => setState(() => _fund = f),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 18),
                  const _Label('Amount'),
                  GridView.count(
                    crossAxisCount: 3,
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 2.4,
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
                    const SizedBox(height: 10),
                    TextField(
                      controller: _other,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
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
                  const SizedBox(height: 18),
                  const _Label('Your details'),
                  TextField(
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    decoration: orgInput('Full name', icon: Icons.person_outline_rounded)
                        .copyWith(errorText: trn(_errors['name'])),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: orgInput('Mobile number', icon: Icons.phone_outlined)
                        .copyWith(errorText: trn(_errors['phone'])),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: orgInput('Email for receipt (optional)',
                        icon: Icons.mail_outline_rounded),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _pan,
                    textCapitalization: TextCapitalization.characters,
                    decoration: orgInput(
                      'PAN (optional)',
                      hint: 'Needed for a tax-deduction receipt',
                      icon: Icons.badge_outlined,
                    ).copyWith(errorText: trn(_errors['pan'])),
                  ),
                  const SizedBox(height: 18),
                  const _Label('Pay with'),
                  Row(
                    children: [
                      for (final p in _PayWith.values) ...[
                        if (p != _PayWith.upi) const SizedBox(width: 8),
                        Expanded(
                          child: _SelectTile(
                            icon: p.icon,
                            label: p.label,
                            selected: _payWith == p,
                            onTap: () => setState(() => _payWith = p),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: () => setState(() {
                      _declared = !_declared;
                      _errors.remove('declared');
                    }),
                    borderRadius: BorderRadius.circular(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Checkbox(
                          value: _declared,
                          activeColor: OrgColors.brandRed,
                          side: BorderSide(
                            color: _errors['declared'] != null
                                ? OrgColors.brandRed
                                : OrgColors.muted,
                            width: 1.5,
                          ),
                          onChanged: (v) => setState(() {
                            _declared = v ?? false;
                            _errors.remove('declared');
                          }),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(
                              'I am a citizen of India and this contribution is '
                              'from my own funds.',
                              style: TextStyle(
                                color: _errors['declared'] != null
                                    ? OrgColors.brandRed
                                    : OrgColors.text,
                                fontSize: 13,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _donate,
            style: orgFilledButton,
            icon: const Icon(Icons.favorite_rounded),
            label: Text(
              _amount > 0 ? 'Donate ₹${formatIndian(_amount)}' : 'Donate',
            ),
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        tr(text).toUpperCase(),
        style: const TextStyle(
          color: OrgColors.muted,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _SelectTile extends StatelessWidget {
  const _SelectTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: selected ? OrgColors.brandRed.withValues(alpha: 0.08) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? OrgColors.brandRed : OrgColors.line,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, color: selected ? OrgColors.brandRed : OrgColors.muted, size: 22),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? OrgColors.brandRed : OrgColors.text,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? OrgColors.brandRed : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? OrgColors.brandRed : OrgColors.line),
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
