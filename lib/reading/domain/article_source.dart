enum ArticleCategory { all, society, business, science, culture }

enum ArticleSourceAccess { free, subscription }

extension ArticleSourceAccessLabel on ArticleSourceAccess {
  String get label => switch (this) {
    ArticleSourceAccess.free => '免费公开',
    ArticleSourceAccess.subscription => '部分需订阅',
  };
}

extension ArticleCategoryLabel on ArticleCategory {
  String get label => switch (this) {
    ArticleCategory.all => '全部',
    ArticleCategory.society => '综合时事',
    ArticleCategory.business => '经济商业',
    ArticleCategory.science => '科技环境',
    ArticleCategory.culture => '人文其他',
  };
}

class ArticleSource {
  const ArticleSource({
    required this.id,
    required this.title,
    required this.titleZh,
    required this.category,
    required this.feedUrl,
    required this.siteUrl,
    required this.readingTag,
    required this.description,
    this.accessNote = '',
    this.access = ArticleSourceAccess.free,
  });

  final String id;
  final String title;
  final String titleZh;
  final ArticleCategory category;
  final String feedUrl;
  final String siteUrl;
  final String readingTag;
  final String description;
  final String accessNote;
  final ArticleSourceAccess access;

  String get displayTitle => titleZh.isNotEmpty ? titleZh : title;

  bool get requiresSubscription =>
      access == ArticleSourceAccess.subscription || accessNote.isNotEmpty;
}

class ReadingCustomFeed {
  const ReadingCustomFeed({
    required this.id,
    required this.title,
    required this.feedUrl,
    required this.createdAt,
    required this.updatedAt,
    this.siteUrl,
    this.category = ArticleCategory.society,
  });

  final String id;
  final String title;
  final String feedUrl;
  final String? siteUrl;
  final ArticleCategory category;
  final DateTime createdAt;
  final DateTime updatedAt;

  ArticleSource toArticleSource() => ArticleSource(
    id: 'custom-$id',
    title: title,
    titleZh: title,
    category: category,
    feedUrl: feedUrl,
    siteUrl: siteUrl ?? feedUrl,
    readingTag: '自定义订阅',
    description: '长期保存的自定义 RSS / Atom 订阅源。',
    accessNote: '自定义源',
  );
}

/// 考研英语阅读中常见的英文媒体，优先使用各站公开 RSS。
const curatedArticleSources = <ArticleSource>[
  ArticleSource(
    id: 'the-guardian',
    title: 'The Guardian',
    titleZh: '《卫报》',
    category: ArticleCategory.society,
    feedUrl: 'https://www.theguardian.com/world/rss',
    siteUrl: 'https://www.theguardian.com/',
    readingTag: '中高级 · 国际时事',
    description: '英国综合新闻与社会文化报道，选题广泛，适合积累时事词汇与论证素材。',
  ),
  ArticleSource(
    id: 'the-new-york-times',
    title: 'The New York Times',
    titleZh: '《纽约时报》',
    category: ArticleCategory.society,
    feedUrl: 'https://rss.nytimes.com/services/xml/rss/nyt/HomePage.xml',
    siteUrl: 'https://www.nytimes.com/',
    readingTag: '中高级 · 综合新闻',
    description: '美国主流媒体，覆盖国际、政治、科技与文化，文章结构清晰、表达地道。',
    accessNote: '部分文章可能需要订阅',
  ),
  ArticleSource(
    id: 'the-washington-post',
    title: 'The Washington Post',
    titleZh: '《华盛顿邮报》',
    category: ArticleCategory.society,
    feedUrl: 'https://feeds.washingtonpost.com/rss/world',
    siteUrl: 'https://www.washingtonpost.com/',
    readingTag: '中高级 · 时事政治',
    description: '以美国政治、国际关系与调查报道见长，适合训练长篇新闻阅读。',
    accessNote: '部分文章可能需要订阅',
  ),
  ArticleSource(
    id: 'christian-science-monitor',
    title: 'The Christian Science Monitor',
    titleZh: '《基督教科学箴言报》',
    category: ArticleCategory.society,
    feedUrl: 'https://rss.csmonitor.com/feeds/world',
    siteUrl: 'https://www.csmonitor.com/',
    readingTag: '中高级 · 国际观察',
    description: '国际新闻与解释性报道并重，叙事平稳，适合精读社会议题与全球动态。',
  ),
  ArticleSource(
    id: 'the-atlantic',
    title: 'The Atlantic',
    titleZh: '《大西洋月刊》',
    category: ArticleCategory.culture,
    feedUrl: 'https://www.theatlantic.com/feed/all/',
    siteUrl: 'https://www.theatlantic.com/',
    readingTag: '高级 · 人文社会',
    description: '政治、文化与科技长篇评论，逻辑严密，适合学习深度议论文写作。',
    accessNote: '部分文章可能需要订阅',
  ),
  ArticleSource(
    id: 'the-economist',
    title: 'The Economist',
    titleZh: '《经济学人》',
    category: ArticleCategory.business,
    feedUrl: 'https://www.economist.com/latest/rss.xml',
    siteUrl: 'https://www.economist.com/',
    readingTag: '高级 · 经济时评',
    description: '全球政治、经济与科技周刊，语言精炼、观点集中，是考研阅读高频来源。',
    accessNote: '部分文章可能需要订阅',
  ),
  ArticleSource(
    id: 'financial-times',
    title: 'Financial Times',
    titleZh: '《金融时报》',
    category: ArticleCategory.business,
    feedUrl: 'https://www.ft.com/rss/home',
    siteUrl: 'https://www.ft.com/',
    readingTag: '高级 · 财经商业',
    description: '国际财经与商业分析，适合积累金融、市场、企业与全球经济类表达。',
    accessNote: '部分文章可能需要订阅',
  ),
  ArticleSource(
    id: 'the-wall-street-journal',
    title: 'The Wall Street Journal',
    titleZh: '《华尔街日报》',
    category: ArticleCategory.business,
    feedUrl: 'https://feeds.a.dj.com/rss/RSSWorldNews.xml',
    siteUrl: 'https://www.wsj.com/',
    readingTag: '中高级 · 商业新闻',
    description: '美国商业、金融与国际新闻报道，标题简洁，信息密度较高。',
    accessNote: '部分文章可能需要订阅',
  ),
  ArticleSource(
    id: 'bloomberg-businessweek',
    title: 'Bloomberg Businessweek',
    titleZh: '《彭博商业周刊》',
    category: ArticleCategory.business,
    feedUrl: 'https://www.bloomberg.com/feeds/businessweek/news.rss',
    siteUrl: 'https://www.bloomberg.com/businessweek',
    readingTag: '中高级 · 商业深度',
    description: '商业趋势、公司案例与全球经济深度报道，适合学习叙事型财经文章。',
    accessNote: '部分文章可能需要订阅',
  ),
  ArticleSource(
    id: 'nature',
    title: 'Nature',
    titleZh: '《自然》',
    category: ArticleCategory.science,
    feedUrl: 'https://www.nature.com/nature.rss',
    siteUrl: 'https://www.nature.com/',
    readingTag: '高级 · 科学研究',
    description: '国际权威科学期刊，涵盖前沿研究、科技政策与科学社会议题。',
    accessNote: '部分论文或报道可能需要订阅',
  ),
  ArticleSource(
    id: 'science',
    title: 'Science',
    titleZh: '《科学》',
    category: ArticleCategory.science,
    feedUrl: 'https://www.science.org/rss/news_current.xml',
    siteUrl: 'https://www.science.org/',
    readingTag: '高级 · 科学新闻',
    description: '综合性科学新闻与研究动态，适合积累科研、医学、环境等学术词汇。',
    accessNote: '部分文章可能需要订阅',
  ),
  ArticleSource(
    id: 'scientific-american',
    title: 'Scientific American',
    titleZh: '《科学美国人》',
    category: ArticleCategory.science,
    feedUrl: 'https://www.scientificamerican.com/platform/syndication/rss/',
    siteUrl: 'https://www.scientificamerican.com/',
    readingTag: '中高级 · 科普科技',
    description: '面向大众的前沿科学解读，解释性强，适合训练科普类说明文阅读。',
  ),
  ArticleSource(
    id: 'new-scientist',
    title: 'New Scientist',
    titleZh: '《新科学家》',
    category: ArticleCategory.science,
    feedUrl: 'https://www.newscientist.com/feed/home/',
    siteUrl: 'https://www.newscientist.com/',
    readingTag: '中高级 · 科技环境',
    description: '科技新闻、环境议题与科学发现，语言直观，常出现雅思和考研类似题材。',
    accessNote: '部分文章可能需要订阅',
  ),
  ArticleSource(
    id: 'time',
    title: 'TIME',
    titleZh: '《时代周刊》',
    category: ArticleCategory.culture,
    feedUrl: 'https://time.com/feed/',
    siteUrl: 'https://time.com/',
    readingTag: '中高级 · 综合周刊',
    description: '国际时事、人物、健康与文化报道，适合拓展社会议题的背景知识。',
  ),
  ArticleSource(
    id: 'newsweek',
    title: 'Newsweek',
    titleZh: '《新闻周刊》',
    category: ArticleCategory.culture,
    feedUrl: 'https://www.newsweek.com/rss',
    siteUrl: 'https://www.newsweek.com/',
    readingTag: '中高级 · 时事文化',
    description: '全球新闻、商业、科技与文化观点，文章长度适中，适合日常阅读。',
  ),
  ArticleSource(
    id: 'bloomberg',
    title: 'Bloomberg',
    titleZh: '彭博社',
    category: ArticleCategory.business,
    feedUrl: 'https://feeds.bloomberg.com/markets/news.rss',
    siteUrl: 'https://www.bloomberg.com/',
    readingTag: '高级 · 全球市场',
    description: '全球市场、公司与宏观经济快讯，适合积累高频财经表达。',
    accessNote: '部分文章可能需要订阅',
  ),
  ArticleSource(
    id: 'huffpost',
    title: 'HuffPost',
    titleZh: '《赫芬顿邮报》',
    category: ArticleCategory.culture,
    feedUrl: 'https://www.huffpost.com/section/news/feed',
    siteUrl: 'https://www.huffpost.com/',
    readingTag: '中级 · 社会文化',
    description: '新闻、生活与文化议题，表达贴近日常，适合从综合新闻过渡到深度阅读。',
  ),
  ArticleSource(
    id: 'aeon',
    title: 'Aeon',
    titleZh: 'Aeon 思想文化',
    category: ArticleCategory.culture,
    feedUrl: 'https://aeon.co/feed.rss',
    siteUrl: 'https://aeon.co/',
    readingTag: '高级 · 人文科普长文',
    description: '免费开放的长篇思想、哲学、心理与科学文章，适合训练论证结构和深度阅读。',
  ),
  ArticleSource(
    id: 'the-conversation',
    title: 'The Conversation',
    titleZh: 'The Conversation 学术对话',
    category: ArticleCategory.science,
    feedUrl: 'https://theconversation.com/articles.atom',
    siteUrl: 'https://theconversation.com/',
    readingTag: '中高级 · 专家解读',
    description: '由学者撰写、编辑审校的科普与公共议题解读，语言清晰，适合积累学术表达。',
  ),
  ArticleSource(
    id: 'npr',
    title: 'NPR News',
    titleZh: 'NPR 新闻',
    category: ArticleCategory.society,
    feedUrl: 'https://feeds.npr.org/1001/rss.xml',
    siteUrl: 'https://www.npr.org/',
    readingTag: '中高级 · 美国公共新闻',
    description: '美国公共广播新闻，覆盖国际、社会、科学与文化，句子自然、信息密度适中。',
  ),
  ArticleSource(
    id: 'bbc-world',
    title: 'BBC News — World',
    titleZh: 'BBC 国际新闻',
    category: ArticleCategory.society,
    feedUrl: 'https://feeds.bbci.co.uk/news/world/rss.xml',
    siteUrl: 'https://www.bbc.com/news/world',
    readingTag: '中级 · 国际时事',
    description: 'BBC 公开国际新闻订阅，语言规范，适合日常时事阅读与听力迁移。',
  ),
  ArticleSource(
    id: 'voa-learning-english',
    title: 'VOA Learning English',
    titleZh: 'VOA 慢速英语',
    category: ArticleCategory.society,
    feedUrl:
        'https://learningenglish.voanews.com/podcast/?count=20&zoneId=1689',
    siteUrl: 'https://learningenglish.voanews.com/',
    readingTag: '初中级 · 分级学习',
    description: '使用有限词汇和较短句子的美国英语学习内容，适合从课内阅读过渡到真实语料。',
  ),
];
