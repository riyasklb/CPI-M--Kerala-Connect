import 'package:flutter/material.dart' hide Text;

import '../../backend/backend.dart';
import '../../l10n/l10n.dart';
import 'top_toast.dart';

/// A scrolling list you can pull down to fetch the latest from the server
/// (meetings, members, tasks, circulars…). Pass [onRefresh] to do something
/// else; by default everything is reloaded.
class PullToRefreshList extends StatelessWidget {
  const PullToRefreshList({super.key, required this.children, this.padding, this.onRefresh});

  final List<Widget> children;
  final EdgeInsetsGeometry? padding;
  final Future<void> Function()? onRefresh;

  Future<void> _refresh(BuildContext context) async {
    try {
      await (onRefresh ?? Backend.refresh)();
    } catch (_) {
      showTopToast(tr('Could not refresh. Check your connection.'), kind: ToastKind.error, context: context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: const Color(0xFFB3121B),
      backgroundColor: Colors.white,
      edgeOffset: MediaQuery.paddingOf(context).top,
      onRefresh: () => _refresh(context),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: padding,
        children: children,
      ),
    );
  }
}
