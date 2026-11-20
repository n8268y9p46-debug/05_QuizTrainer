// ============================================================================
// widgets/option_tile.dart —— 选项行
//
// 一个选项在四种状态下外观不同：普通 / 已选 / 正确 / 错误。
// 想改选项样式只改这里，考试页与复盘页都用同一个组件。
// ============================================================================

import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';

enum OptionState { normal, selected, correct, wrong }

class OptionTile extends StatelessWidget {
  final int index; // 展示顺序下标（0 → A）
  final String text;
  final OptionState state;
  final bool isMultiple;
  final VoidCallback? onTap;

  const OptionTile({
    super.key,
    required this.index,
    required this.text,
    this.state = OptionState.normal,
    this.isMultiple = false,
    this.onTap,
  });

  Color _border(BuildContext context) {
    switch (state) {
      case OptionState.selected:
        return Theme.of(context).colorScheme.primary;
      case OptionState.correct:
        return AppColors.ok;
      case OptionState.wrong:
        return AppColors.bad;
      case OptionState.normal:
        return AppColors.divider;
    }
  }

  Color _bg(BuildContext context) {
    switch (state) {
      case OptionState.selected:
        return Theme.of(context).colorScheme.primaryContainer;
      case OptionState.correct:
        return AppColors.okSoft;
      case OptionState.wrong:
        return AppColors.badSoft;
      case OptionState.normal:
        return Colors.transparent;
    }
  }

  Color _badge(BuildContext context) {
    switch (state) {
      case OptionState.selected:
        return Theme.of(context).colorScheme.primary;
      case OptionState.correct:
        return AppColors.ok;
      case OptionState.wrong:
        return AppColors.bad;
      case OptionState.normal:
        return AppColors.inkSoft;
    }
  }

  @override
  Widget build(BuildContext context) {
    final letter = String.fromCharCode(65 + index);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color:
            Theme.of(context).brightness == Brightness.dark &&
                state != OptionState.normal
            ? Color.alphaBlend(
                _badge(context).withValues(alpha: 0.38),
                Theme.of(context).colorScheme.surface,
              )
            : _bg(context),
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              border: Border.all(
                color: _border(context),
                width: state == OptionState.normal ? 1 : 1.6,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _badge(context),
                    borderRadius: BorderRadius.circular(isMultiple ? 6 : 13),
                  ),
                  child: Text(
                    letter,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.45,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? Colors.white
                          : AppColors.ink,
                    ),
                  ),
                ),
                if (state == OptionState.correct)
                  const Icon(Icons.check_circle, color: AppColors.ok, size: 20),
                if (state == OptionState.wrong)
                  const Icon(Icons.cancel, color: AppColors.bad, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
