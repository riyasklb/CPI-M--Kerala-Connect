import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import 'party_style.dart';

/// The white top bar used by the inner pages (Meetings, Tasks, Circulars,
/// Chats, Quick polls): a serif title with a small grey line under it.
PreferredSizeWidget palAppBar(String title, {String? subtitle, List<Widget>? actions, Widget? titleWidget}) => AppBar(
      backgroundColor: Pal.page,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      foregroundColor: Pal.ink,
      centerTitle: false,
      title: titleWidget ??
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              PageTitle(title),
              if (subtitle != null)
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: Pal.sansFont,
                    fontFamilyFallback: Pal.sansFallback,
                    color: Pal.muted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w400,
                  ),
                ),
            ],
          ),
      actions: [...?actions, if (actions != null) const SizedBox(width: 6)],
    );

/// A page's title: a long one gets a little smaller instead of being cut.
class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key, this.size = 19});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(text, maxLines: 1, style: Pal.serif(size: size, weight: FontWeight.w600)),
      );
}

/// Tabs as words with a small count, and a red line under the chosen one.
/// A tab in [alert] shows its count in red when it is above 0.
class LineTabs extends StatelessWidget {
  const LineTabs({
    super.key,
    required this.labels,
    this.counts,
    required this.index,
    required this.onTap,
    this.alert = const {},
  });

  final List<String> labels;
  /// A small number after each label; none when null.
  final List<int>? counts;
  final int index;
  final ValueChanged<int> onTap;
  final Set<int> alert;

  static const _fill = Color(0xFFF4F0EE);

  @override
  Widget build(BuildContext context) {
    final scroll = labels.length > 3;
    Widget seg(int i) {
      final on = index == i;
      final n = counts?[i] ?? 0;
      final red = alert.contains(i) && n > 0;
      final tabWidget = Semantics(
          button: true,
          selected: on,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onTap(i);
            },
            child: SizedBox(
              height: 46,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: scroll ? 0 : 2),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(labels[i],
                              style: TextStyle(
                                color: on ? Pal.ink : Pal.muted,
                                fontSize: 14,
                                fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                              )),
                          if (counts != null) ...[
                          const SizedBox(width: 6),
                          Container(
                            constraints: const BoxConstraints(minWidth: 22),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: red ? Pal.red : (on ? Pal.redSoft : _fill),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text('$n',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: red ? Colors.white : (on ? Pal.red : Pal.muted),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                )),
                          ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 2.5,
                    margin: EdgeInsets.symmetric(horizontal: scroll ? 0 : 8),
                    decoration: BoxDecoration(
                      color: on ? Pal.red : Colors.transparent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      if (scroll) {
        return Padding(
          padding: EdgeInsets.only(right: i == labels.length - 1 ? 0 : 22),
          child: IntrinsicWidth(child: tabWidget),
        );
      }
      return Expanded(flex: tr(labels[i]).length.clamp(8, 14), child: tabWidget);
    }

    return DecoratedBox(
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Pal.line, width: 1))),
      child: scroll
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(children: [for (var i = 0; i < labels.length; i++) seg(i)]),
            )
          : Row(children: [for (var i = 0; i < labels.length; i++) seg(i)]),
    );
  }
}
