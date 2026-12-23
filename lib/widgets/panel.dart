import 'package:flutter/cupertino.dart' show CupertinoSwitch;
import 'package:flutter/material.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';

/// An inset group of rows on white, separated by hairlines.
class Panel extends StatelessWidget {
  final List<Widget> children;

  /// Outlines a group that needs attention.
  final bool isWarning;

  const Panel({super.key, required this.children, this.isWarning = false});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: isWarning ? const BorderSide(color: AppColors.red, width: 1.5) : BorderSide.none,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, child) in children.indexed) ...[if (i > 0) const Divider(indent: 16), child],
        ],
      ),
    );
  }
}

/// Icon, label, optional detail line and a trailing control.
class PanelRow extends StatelessWidget {
  final IconData? icon;
  final String label;
  final String? detail;
  final Widget? trailing;
  final VoidCallback? onTap;

  const PanelRow({
    super.key,
    this.icon,
    required this.label,
    this.detail,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              if (icon != null) ...[IconTile(icon!), const SizedBox(width: 14)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: AppText.body, maxLines: 2, overflow: TextOverflow.ellipsis),
                    if (detail != null)
                      Text(detail!, style: AppText.detail, maxLines: 2, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 12), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

/// A [PanelRow] whose whole width toggles a switch.
class SwitchRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? detail;
  final bool value;
  final VoidCallback onToggle;

  const SwitchRow({
    super.key,
    required this.icon,
    required this.label,
    this.detail,
    required this.value,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: PanelRow(
        icon: icon,
        label: label,
        detail: detail,
        onTap: onToggle,
        trailing: CupertinoSwitch(value: value, activeTrackColor: AppColors.green, onChanged: (_) => onToggle()),
      ),
    );
  }
}

/// Bottom sheet listing choices as plain rows. [rows] receives the sheet's context.
Future<void> showRowSheet(BuildContext context, List<Widget> Function(BuildContext) rows) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Panel(children: rows(sheetContext)),
        ),
      ),
    ),
  );
}
