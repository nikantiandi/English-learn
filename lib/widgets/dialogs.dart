import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'ui_primitives.dart';

Future<void> showHelpDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierColor: context.palette.dialogBarrier,
    builder: (dialogContext) {
      return Dialog(
        backgroundColor: context.palette.panel,
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.dialog),
          side: BorderSide(color: context.palette.border),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 660),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.auto_stories_outlined,
                      size: 18,
                      color: context.palette.greenDeep,
                    ),
                    const SizedBox(width: 8),
                    Semantics(
                      header: true,
                      child: Text(
                        '使用说明',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: context.palette.ink,
                        ),
                      ),
                    ),
                    const Spacer(),
                    AppIconButton(
                      icon: Icons.close,
                      size: 34,
                      iconSize: 16,
                      tooltip: '关闭',
                      color: context.palette.muted,
                      onPressed: () => Navigator.of(dialogContext).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                for (final (index, title, text) in const [
                  (
                    1,
                    '听力精听',
                    '支持播客发现、粘贴 B 站 / YouTube / 抖音 / RSS 链接，或直接拖入/选择本地音视频生成双语精听材料；访问海外站点可在「设置 → 下载与网络」配置代理与 Cookie。',
                  ),
                  (
                    2,
                    '文本阅读与积累本',
                    '支持外刊推荐、网址抓取、文档（TXT/MD/EPUB/PDF）与粘贴导入；阅读中可查词、生成 AI 逐段翻译与导读，生词与笔记自动汇总到「积累本」。',
                  ),
                  (
                    3,
                    '题目练习',
                    '内置考研英语历年真题，支持套卷计时、专项突破、错题本复习与 AI 解析评分，退出时自动保存答题进度。',
                  ),
                  (
                    4,
                    '打卡与数据同步',
                    '每日精听满 10 分钟、完成文本阅读或提交 1 次练习均会自动打卡；在左下角「学习档案」中可导出本地全量备份或启用云同步。',
                  ),
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 20,
                          height: 20,
                          margin: const EdgeInsets.only(top: 1),
                          decoration: BoxDecoration(
                            color: context.palette.greenSoft,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '$index',
                            style: TextStyle(
                              fontSize: 11,
                              color: context.palette.greenDeep,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '$title：',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: context.palette.ink,
                                  ),
                                ),
                                TextSpan(text: text),
                              ],
                            ),
                            style: TextStyle(
                              fontSize: 12.8,
                              height: 1.6,
                              color: context.palette.inkSoft,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 4),
                Text(
                  '全局快捷键',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: context.palette.inkSoft,
                  ),
                ),
                const SizedBox(height: 6),
                _ShortcutBox(
                  items: const [
                    (['Ctrl', 'K'], '全局命令面板'),
                    (['Ctrl', '1–4'], '切换首页 / 精听 / 阅读 / 练习'),
                    (['Ctrl', 'B'], '收起 / 展开侧栏'),
                    (['Ctrl', ','], '设置中心'),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '精听页快捷键',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: context.palette.inkSoft,
                  ),
                ),
                const SizedBox(height: 6),
                _ShortcutBox(
                  items: const [
                    (['空格'], '播放 / 暂停'),
                    (['↑', '↓'], '上 / 下一句'),
                    (['←', '→'], '快退 / 快进 5 秒'),
                    (['R', 'L', 'V', 'S'], '重播 / 循环 / 显隐 / 难句'),
                    (['[', ']', '1/2/3'], '倍速 / 模式'),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '阅读与闪卡快捷键',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: context.palette.inkSoft,
                  ),
                ),
                const SizedBox(height: 6),
                _ShortcutBox(
                  items: const [
                    (['J', 'K'], '上 / 下一段'),
                    (['Ctrl', 'F'], '文内搜索'),
                    (['Ctrl', '+/-'], '调整字号'),
                    (['Space', '1', '2'], '闪卡翻面 / 重练 / 掌握'),
                  ],
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: AppButton(
                    variant: AppButtonVariant.primary,
                    label: '知道了',
                    onPressed: () => Navigator.of(dialogContext).pop(),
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

class _ShortcutBox extends StatelessWidget {
  const _ShortcutBox({required this.items});

  final List<(List<String>, String)> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: context.palette.logBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.palette.cardBorder),
      ),
      child: Wrap(
        spacing: 14,
        runSpacing: 8,
        children: [
          for (final (keys, desc) in items)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < keys.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  AppKeyCap(keys[i]),
                ],
                const SizedBox(width: 6),
                Text(
                  desc,
                  style: TextStyle(fontSize: 12, color: context.palette.inkSoft),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
