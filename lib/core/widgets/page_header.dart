import 'package:flutter/material.dart';

class PageHeader extends StatelessWidget {
  const PageHeader(this.title, {super.key, this.color});

  final String title;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w800,
        height: 1.15,
        color: color ?? Theme.of(context).colorScheme.onSurface,
      ),
    );
  }
}

/// Matches the leading slot of the standard AppBar in custom page headers.
class PageBackButton extends StatelessWidget {
  const PageBackButton({
    super.key,
    this.color,
    this.tooltip,
    this.onPressed,
    this.enabled = true,
    this.icon = const Icon(Icons.arrow_back_rounded),
  });

  final Color? color;
  final String? tooltip;
  final VoidCallback? onPressed;
  final bool enabled;
  final Widget icon;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: kToolbarHeight,
    child: Center(
      child: IconButton(
        tooltip: tooltip ?? MaterialLocalizations.of(context).backButtonTooltip,
        color: color ?? Theme.of(context).appBarTheme.foregroundColor,
        onPressed: enabled
            ? onPressed ?? () => Navigator.maybePop(context)
            : null,
        icon: icon,
      ),
    ),
  );
}

/// Header with the back arrow beside the title and the subtitle below it.
class BackPageHeader extends StatelessWidget {
  const BackPageHeader(this.title, {super.key, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const PageBackButton(),
              Expanded(
                child: Container(
                  constraints: const BoxConstraints(minHeight: kToolbarHeight),
                  alignment: AlignmentDirectional.centerStart,
                  child: PageHeader(title),
                ),
              ),
            ],
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: kToolbarHeight),
              child: Text(
                subtitle!,
                style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
  }
}
