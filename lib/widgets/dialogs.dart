import 'package:material_ui/material_ui.dart';

import '../theme.dart';

Future<void> showHelpDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.16),
    builder: (dialogContext) {
      return Dialog(
        backgroundColor: Colors.white,
        elevation: 12,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 620),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.headphones,
                      size: 17,
                      color: AppColors.greenDeep,
                    ),
                    const SizedBox(width: 7),
                    Semantics(
                      header: true,
                      child: const Text(
                        '怎么用',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: const Icon(
                        Icons.close,
                        size: 16,
                        color: AppColors.muted,
                      ),
                      constraints: const BoxConstraints.tightFor(
                        width: 30,
                        height: 30,
                      ),
                      padding: EdgeInsets.zero,
                      style: IconButton.styleFrom(
                        hoverColor: AppColors.hover,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                for (final (index, text) in const [
                  (
                    1,
                    '在底部粘贴抖音、YouTube、B 站或主流新闻视频链接（支持整段分享文案），或点左下角「+」导入本地音视频，然后点「开始生成」。',
                  ),
                  (
                    2,
                    '访问 YouTube 或抖音等需要网络代理/Cookie 的站点时，可在左下角「设置 → 下载与网络」中配置代理与浏览器 Cookie / cookies.txt。',
                  ),
                  (3, '完成后点「打开精听」，或在左侧「最近精听」选择任意一集。'),
                  (
                    4,
                    '精听页支持 0.5–1.5 倍速、断点续听、难句收藏（★）、盲听先看英文再看中文；点击句子播完本句暂停，开启「逐句停顿」可按空格逐句推进。',
                  ),
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 17,
                          height: 17,
                          margin: const EdgeInsets.only(top: 1),
                          decoration: const BoxDecoration(
                            color: AppColors.greenSoft,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '$index',
                            style: const TextStyle(
                              fontSize: 9.5,
                              color: AppColors.greenDeep,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            text,
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.6,
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 2),
                const Text(
                  '默认模式和速度可以在左下角齿轮的「设置」里调整。',
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.6,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.logBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: const Wrap(
                    spacing: 14,
                    runSpacing: 8,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _KeyChip('空格'),
                          SizedBox(width: 5),
                          Text(
                            '播放 / 暂停',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _KeyChip('↑'),
                          _KeyChip('↓'),
                          SizedBox(width: 5),
                          Text(
                            '上 / 下一句',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _KeyChip('←'),
                          _KeyChip('→'),
                          SizedBox(width: 5),
                          Text(
                            '快退 / 快进 5 秒',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _KeyChip('R'),
                          _KeyChip('L'),
                          _KeyChip('V'),
                          _KeyChip('S'),
                          SizedBox(width: 5),
                          Text(
                            '重播 / 循环 / 显隐 / 难句',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _KeyChip('['),
                          _KeyChip(']'),
                          _KeyChip('1/2/3'),
                          SizedBox(width: 5),
                          Text(
                            '倍速 / 模式',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      textStyle: const TextStyle(fontSize: 12),
                    ),
                    child: const Text('知道了'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _KeyChip extends StatelessWidget {
  const _KeyChip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 3),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 10, color: AppColors.inkSoft),
      ),
    );
  }
}
