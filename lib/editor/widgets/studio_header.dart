import 'package:material_ui/material_ui.dart';

import '../../theme/studio_dialog.dart';
import '../../theme/studio_theme.dart';
import '../editor_view_model.dart';

class StudioHeader extends StatelessWidget {
  const StudioHeader({
    super.key,
    required this.mode,
    required this.select,
    required this.collection,
    required this.actions,
    this.projectName,
    this.unsaved = false,
    this.projectNameController,
    this.projectNameEditable = false,
    this.projectNameEnabled = true,
    this.projectNameError,
    this.onProjectNameChanged,
    this.onProjectNameSubmitted,
  });
  final EditorMode mode;
  final ValueChanged<EditorMode>? select;
  final Widget collection;
  final List<Widget> actions;
  final String? projectName;
  final bool unsaved;
  final TextEditingController? projectNameController;
  final bool projectNameEditable;
  final bool projectNameEnabled;
  final String? projectNameError;
  final ValueChanged<String>? onProjectNameChanged;
  final ValueChanged<String>? onProjectNameSubmitted;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final scale = StudioBreakpoints.textScale(context);
    final wide = width >= StudioBreakpoints.headerWide * scale;
    final medium = !wide && width >= StudioBreakpoints.headerMedium * scale;
    final veryCompact = width < StudioBreakpoints.headerMedium * scale;
    final brand = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (width >= 320)
          const Icon(Icons.layers_outlined, size: 19, color: StudioColors.ink),
        if (width >= 320) const SizedBox(width: 6),
        const Text(
          'Cardmaker',
          style: TextStyle(
            fontSize: 15,
            letterSpacing: -.35,
            fontWeight: FontWeight.w800,
            color: StudioColors.ink,
          ),
        ),
      ],
    );
    final modes = SizedBox(
      width: veryCompact ? double.infinity : null,
      child: StudioSegmented<EditorMode>(
        items: [
          for (final item in EditorMode.values)
            (value: item, label: item.label, icon: null, semanticLabel: null),
        ],
        value: mode,
        enabled: select != null,
        expand: veryCompact,
        onChanged: select ?? (_) {},
      ),
    );
    final cardsBtn = SizedBox(width: wide ? 104 : 96, child: collection);
    return Container(
      decoration: const BoxDecoration(
        color: StudioColors.surface,
        border: Border(bottom: BorderSide(color: StudioColors.border)),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: veryCompact ? 10 : 14,
        vertical: veryCompact ? 4 : 8,
      ),
      child: wide
          // Wide desktop: ONE clean 52px header bar matching the HTML.
          ? Row(
              children: [
                brand,
                if (projectName != null) ...[
                  const SizedBox(width: 10),
                  Container(width: 1, height: 18, color: StudioColors.border),
                  const SizedBox(width: 10),
                  Flexible(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 250),
                      child: _projectStatus(),
                    ),
                  ),
                ],
                const SizedBox(width: 12),
                modes,
                const Spacer(),
                cardsBtn,
                const SizedBox(width: 6),
                ...actions,
              ],
            )
          : medium
          // Medium / half-screen: EXACTLY matches the HTML 2-row header.
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Flexible(
                      flex: 0,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: brand,
                      ),
                    ),
                    if (projectName != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        width: 1,
                        height: 18,
                        color: StudioColors.border,
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: _projectStatus()),
                    ] else
                      const Spacer(),
                    const SizedBox(width: 10),
                    Flexible(
                      flex: 0,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: modes,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(children: [cardsBtn, const SizedBox(width: 6), ...actions]),
              ],
            )
          // Narrow mobile (320px / 1.8× text): compact stacked layout.
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: brand,
                            ),
                          ),
                          const SizedBox(width: 4),
                          SizedBox(width: 44, child: collection),
                        ],
                      ),
                    ),
                    ...actions,
                  ],
                ),
                const SizedBox(height: 6),
                if (projectName != null) ...[
                  _projectStatus(),
                  const SizedBox(height: 6),
                ],
                modes,
              ],
            ),
    );
  }

  Widget _projectStatus() => LayoutBuilder(
    builder: (context, constraints) {
      final label = Text(
        projectName!,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w700),
      );
      final status = unsaved
          ? Semantics(
              label: 'Unsaved',
              child: ExcludeSemantics(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: StudioColors.warningSurface,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: StudioColors.warningText,
                          shape: BoxShape.circle,
                        ),
                        child: SizedBox(width: 6, height: 6),
                      ),
                      SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          'Unsaved',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: StudioColors.warningText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : null;
      if (projectNameEditable) {
        final field = TextField(
          key: const ValueKey('project-name-editor'),
          controller: projectNameController,
          enabled: projectNameEnabled,
          textInputAction: TextInputAction.done,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: StudioColors.textPrimary,
          ),
          decoration: InputDecoration(
            hintText: 'Project name',
            errorText: projectNameError,
            isDense: true,
            filled: true,
            fillColor: Colors.transparent,
            hoverColor: StudioColors.surfaceSubtle,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 6,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(StudioMetrics.radiusSm),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(StudioMetrics.radiusSm),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(StudioMetrics.radiusSm),
              borderSide: const BorderSide(color: StudioColors.ink),
            ),
          ),
          onChanged: onProjectNameChanged,
          onSubmitted: onProjectNameSubmitted,
        );
        if (constraints.maxWidth < 132) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [field, ?status],
          );
        }
        return Row(
          children: [
            Expanded(child: field),
            if (status != null) ...[const SizedBox(width: 8), status],
          ],
        );
      }
      if (constraints.maxWidth < 132) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [label, ?status],
        );
      }
      return Row(
        children: [
          Expanded(child: label),
          if (status != null) ...[const SizedBox(width: 8), status],
        ],
      );
    },
  );
}
