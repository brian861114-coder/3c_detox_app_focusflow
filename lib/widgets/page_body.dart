import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// A tab's content: title row, then [children] in one scroll view.
class PageBody extends StatelessWidget {
  final String title;
  final List<Widget> actions;
  final List<Widget> children;

  /// Pinned under the scroll view, e.g. the page's main action.
  final Widget? footer;

  const PageBody({super.key, required this.title, this.actions = const [], required this.children, this.footer});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(
                        children: [
                          Expanded(child: Text(title, style: AppText.pageTitle)),
                          ...actions,
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...children,
                  ],
                ),
              ),
              if (footer != null) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: footer),
            ],
          ),
        ),
      ),
    );
  }
}

class EmptyMessage extends StatelessWidget {
  final String text;
  const EmptyMessage(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
        child: Text(text, textAlign: TextAlign.center, style: AppText.body),
      );
}
