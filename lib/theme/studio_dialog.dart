import 'package:material_ui/material_ui.dart';

import 'studio_theme.dart';

/// Standard modal dialog shell matching Cardmaker's monochrome studio chrome.
///
/// Use this instead of raw Material [AlertDialog] so every modal shares the
/// same crisp white surface, 1px hairline dividers, ambient shadow, header close
/// control, and footer action alignment.
class StudioDialog extends StatelessWidget {
  const StudioDialog({
    super.key,
    required this.title,
    this.subtitle,
    required this.content,
    this.actions = const [],
    this.width = 420,
    this.maxHeight = 680,
    this.contentPadding = const EdgeInsets.fromLTRB(20, 16, 20, 16),
    this.scrollable = true,
    this.onClose,
    this.leading,
    this.closeTooltip = 'Close',
  });

  final String title;
  final String? subtitle;
  final Widget content;
  final List<Widget> actions;
  final double width;
  final double maxHeight;
  final EdgeInsetsGeometry contentPadding;
  final bool scrollable;
  final VoidCallback? onClose;
  final Widget? leading;
  final String closeTooltip;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final availableWidth = (media.size.width - 32).clamp(240.0, width);
    final availableHeight = (media.size.height - media.viewInsets.vertical - 40)
        .clamp(220.0, maxHeight);

    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: availableWidth,
          maxHeight: availableHeight,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: StudioColors.surface,
            borderRadius: BorderRadius.circular(StudioMetrics.radiusXl),
            border: Border.all(color: StudioColors.border),
            boxShadow: const [
              BoxShadow(
                color: Color(0x240f172a),
                blurRadius: 36,
                spreadRadius: -8,
                offset: Offset(0, 18),
              ),
              BoxShadow(
                color: Color(0x0d0f172a),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            color: StudioColors.surface,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(context),
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: StudioColors.border,
                ),
                Flexible(
                  child: scrollable
                      ? SingleChildScrollView(
                          padding: contentPadding,
                          child: content,
                        )
                      : Padding(padding: contentPadding, child: content),
                ),
                if (actions.isNotEmpty) ...[
                  const Divider(
                    height: 1,
                    thickness: 1,
                    color: StudioColors.border,
                  ),
                  Container(
                    color: const Color(0xfffafafa),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: actions,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 10)],
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                    color: StudioColors.textPrimary,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: StudioColors.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: closeTooltip,
            onPressed: onClose ?? () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.close, size: 18),
            color: StudioColors.textSecondary,
            style: IconButton.styleFrom(
              minimumSize: const Size(34, 34),
              maximumSize: const Size(34, 34),
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
              ),
              hoverColor: StudioColors.surfaceSubtle,
            ),
          ),
        ],
      ),
    );
  }
}

/// Single studio-styled segmented tab control used across the header, editor
/// dock, and dialogs.
class StudioSegmented<T> extends StatelessWidget {
  const StudioSegmented({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
    this.semanticsLabel,
    this.enabled = true,
    this.expand = true,
    this.compact = false,
  });

  final List<({T value, String label, IconData? icon, String? semanticLabel})>
  items;
  final T value;
  final ValueChanged<T> onChanged;
  final String? semanticsLabel;
  final bool enabled;

  /// When `true`, segments share the full available width equally.
  /// When `false`, the control hugs its intrinsic content width.
  final bool expand;

  /// Uses tighter padding, height, and font size for dense toolbar chrome.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final trackRadius = compact
        ? StudioMetrics.radiusMd
        : StudioMetrics.radiusMd + 2;
    Widget tab(
      ({T value, String label, IconData? icon, String? semanticLabel}) item,
    ) => _StudioSegmentTab(
      label: item.label,
      icon: item.icon,
      semanticLabel: item.semanticLabel ?? item.label,
      selected: item.value == value,
      enabled: enabled,
      expand: expand,
      compact: compact,
      onTap: () => onChanged(item.value),
    );
    final control = Container(
      padding: EdgeInsets.all(compact ? 2 : 3),
      decoration: BoxDecoration(
        color: StudioColors.surfaceMuted,
        borderRadius: BorderRadius.circular(trackRadius),
        border: Border.all(color: StudioColors.border),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [
          for (final item in items)
            expand ? Expanded(child: tab(item)) : tab(item),
        ],
      ),
    );
    if (semanticsLabel == null) return control;
    return Semantics(label: semanticsLabel, child: control);
  }
}

class _StudioSegmentTab extends StatelessWidget {
  const _StudioSegmentTab({
    required this.label,
    required this.semanticLabel,
    required this.selected,
    required this.enabled,
    required this.expand,
    required this.compact,
    required this.onTap,
    this.icon,
  });

  final String label;
  final String semanticLabel;
  final IconData? icon;
  final bool selected;
  final bool enabled;
  final bool expand;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tabRadius = compact ? StudioMetrics.radiusSm : StudioMetrics.radiusMd;
    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: compact ? 12 : 13,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        color: !enabled
            ? StudioColors.textDisabled
            : selected
            ? StudioColors.textPrimary
            : StudioColors.textSecondary,
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: semanticLabel,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(tabRadius),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOut,
            constraints: BoxConstraints(minHeight: compact ? 28 : 34),
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 10 : (expand ? 10 : 14),
              vertical: compact ? 4 : 6,
            ),
            decoration: BoxDecoration(
              color: selected ? StudioColors.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(tabRadius),
              boxShadow: selected
                  ? const [
                      BoxShadow(
                        color: Color(0x14000000),
                        blurRadius: 3,
                        offset: Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: compact ? 14 : 15,
                    color: !enabled
                        ? StudioColors.textDisabled
                        : selected
                        ? StudioColors.textPrimary
                        : StudioColors.textSecondary,
                  ),
                  SizedBox(width: compact ? 4 : 6),
                ],
                expand ? Flexible(child: text) : text,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Crisp field label placed above studio text inputs (no notched M3 label).
class StudioFieldLabel extends StatelessWidget {
  const StudioFieldLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: StudioColors.textSecondary,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Consistent studio [InputDecoration] matching the editor inspector inputs.
InputDecoration studioInputDecoration({
  String? hintText,
  String? errorText,
  Widget? prefixIcon,
  Widget? suffixIcon,
  bool dense = false,
}) {
  return InputDecoration(
    hintText: hintText,
    hintStyle: const TextStyle(
      fontSize: 13,
      color: StudioColors.textDisabled,
      fontWeight: FontWeight.w400,
    ),
    errorText: errorText,
    errorMaxLines: 2,
    errorStyle: const TextStyle(
      fontSize: 11.5,
      color: StudioColors.errorText,
      height: 1.3,
    ),
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    isDense: dense,
    filled: true,
    fillColor: StudioColors.surface,
    contentPadding: EdgeInsets.symmetric(
      horizontal: 12,
      vertical: dense ? 9 : 11,
    ),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
      borderSide: const BorderSide(color: StudioColors.borderStrong),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
      borderSide: const BorderSide(color: StudioColors.borderStrong),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
      borderSide: const BorderSide(color: StudioColors.ink, width: 1.5),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
      borderSide: const BorderSide(color: StudioColors.errorText),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
      borderSide: const BorderSide(color: StudioColors.errorText, width: 1.5),
    ),
    disabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
      borderSide: const BorderSide(color: StudioColors.border),
    ),
  );
}

enum StudioNoticeTone { info, warning, error }

/// Flat, calm inline notice box for dialog errors, hints, and warnings.
class StudioNotice extends StatelessWidget {
  const StudioNotice({
    super.key,
    required this.message,
    this.tone = StudioNoticeTone.info,
    this.icon,
    this.liveRegion = false,
  });

  final String message;
  final StudioNoticeTone tone;
  final IconData? icon;
  final bool liveRegion;

  @override
  Widget build(BuildContext context) {
    final (bg, border, fg, defaultIcon) = switch (tone) {
      StudioNoticeTone.error => (
        StudioColors.errorSurface,
        const Color(0xfffecaca),
        StudioColors.errorText,
        Icons.error_outline_rounded,
      ),
      StudioNoticeTone.warning => (
        StudioColors.warningSurface,
        const Color(0xfffde68a),
        StudioColors.warningText,
        Icons.warning_amber_rounded,
      ),
      StudioNoticeTone.info => (
        StudioColors.surfaceSubtle,
        StudioColors.border,
        StudioColors.textSecondary,
        Icons.info_outline_rounded,
      ),
    };

    final box = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon ?? defaultIcon, size: 15, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12, color: fg, height: 1.35),
            ),
          ),
        ],
      ),
    );
    return liveRegion ? Semantics(liveRegion: true, child: box) : box;
  }
}

/// Primary solid-ink button styled for studio dialog footers.
class StudioPrimaryButton extends StatelessWidget {
  const StudioPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.destructive = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final bool destructive;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final bg = destructive ? StudioColors.errorText : StudioColors.ink;
    return FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: Colors.white,
        disabledBackgroundColor: StudioColors.surfaceMuted,
        disabledForegroundColor: StudioColors.textDisabled,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        minimumSize: const Size(0, 38),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
        ),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      child: busy
          ? const SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: StudioColors.textDisabled,
              ),
            )
          : icon == null
          ? Text(label)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
    );
  }
}

/// Subtle outlined secondary button for studio dialog footers.
class StudioSecondaryButton extends StatelessWidget {
  const StudioSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: StudioColors.textPrimary,
        backgroundColor: StudioColors.surface,
        side: const BorderSide(color: StudioColors.borderStrong),
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        minimumSize: const Size(0, 38),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
        ),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      ),
      child: icon == null
          ? Text(label)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
    );
  }
}
