import 'package:material_ui/material_ui.dart';

import '../../../theme/studio_theme.dart';

/// Live text input shown in the `SELECTION` inspector for text layers
/// (matching the HTML redesign). Typing updates the card face immediately.
class TextContentEditor extends StatefulWidget {
  const TextContentEditor({
    super.key,
    required this.text,
    required this.onPreview,
    required this.onCommit,
  });

  final String text;
  final ValueChanged<String> onPreview;
  final ValueChanged<String> onCommit;

  @override
  State<TextContentEditor> createState() => _TextContentEditorState();
}

class _TextContentEditorState extends State<TextContentEditor> {
  late final _controller = TextEditingController(text: widget.text);
  final _focus = FocusNode();

  @override
  void didUpdateWidget(covariant TextContentEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && oldWidget.text != widget.text) {
      _controller.text = widget.text;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Text',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: StudioColors.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          key: const ValueKey('selection-text-input'),
          controller: _controller,
          focusNode: _focus,
          textInputAction: TextInputAction.done,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: StudioColors.textPrimary,
          ),
          decoration: InputDecoration(
            isDense: true,
            hintText: 'Enter text',
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 9,
            ),
            filled: true,
            fillColor: StudioColors.surfaceSubtle,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
              borderSide: const BorderSide(color: StudioColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
              borderSide: const BorderSide(color: StudioColors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
              borderSide: const BorderSide(color: StudioColors.ink),
            ),
          ),
          onChanged: widget.onPreview,
          onSubmitted: widget.onCommit,
          onTapOutside: (_) {
            if (_focus.hasFocus) {
              widget.onCommit(_controller.text);
              _focus.unfocus();
            }
          },
        ),
      ],
    );
  }
}
