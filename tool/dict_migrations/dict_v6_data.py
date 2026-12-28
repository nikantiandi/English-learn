# -*- coding: utf-8 -*-
"""Curated P2 (v6) content for offline_dict.sqlite.gz:

- MODERN_ENTRIES: high-frequency modern / digital / abbreviation entries that
  ECDICT lacks (3D, MP3, COVID-19, 5G, U.S., e.g., ...).
- MODERN_ENTRY_UPDATES: modern senses / phonetics for existing legacy entries
  (startup, offline, AR, VR, Python, Java, HTML, ...).
- CONTRACTION_ENTRIES / CONTRACTION_UPDATES: missing contractions
  (mustn't, needn't, mightn't, oughtn't, there's) and a shan't repair.
- CORE_EXAMPLES: bilingual examples for high-frequency exam core entries that
  had no example at all (mostly KY / CET6 / IELTS).
- MULTI_EXAMPLES: POS/sense-grouped examples for additional high-frequency
  polysemous verbs (take, make, get, ...), written in the same shape as v4.
- EXAMPLE_TEXT_FIXES: awkward existing translations for modern words.
"""

from __future__ import annotations

# ---------------------------------------------------------------------------
# New modern / digital / abbreviation entries
# key -> (word, uk, us_or_None, translation, en_definition, example, example_zh)
# ---------------------------------------------------------------------------

MODERN_ENTRIES: dict[str, tuple[str, str, str | None, str, str, str, str]] = {
    "3d": (
        "3D",
        "ˌθriː ˈdiː",
        None,
        "abbr. 三维的；立体的（three-dimensional）",
        "adj. relating to three dimensions; three-dimensional",
        "The museum uses 3D scanning to preserve ancient statues.",
        "这家博物馆用三维扫描技术保护古代雕像。",
    ),
    "3g": (
        "3G",
        "ˌθriː ˈdʒiː",
        None,
        "abbr. 第三代移动通信技术（third-generation）",
        "n. the third generation of mobile telecommunications technology",
        "Older phones still rely on 3G networks in some rural areas.",
        "在一些农村地区，较旧的手机仍依赖 3G 网络。",
    ),
    "4g": (
        "4G",
        "ˌfɔː ˈdʒiː",
        "ˌfɔːr ˈdʒiː",
        "abbr. 第四代移动通信技术（fourth-generation）",
        "n. the fourth generation of mobile telecommunications technology",
        "A 4G connection is fast enough for most daily tasks.",
        "4G 连接对大多数日常任务来说已经足够快。",
    ),
    "5g": (
        "5G",
        "ˌfaɪv ˈdʒiː",
        None,
        "abbr. 第五代移动通信技术（fifth-generation）",
        "n. the fifth generation of mobile telecommunications technology",
        "The new factory uses 5G technology to connect its machines.",
        "这家新工厂用 5G 技术连接机器设备。",
    ),
    "mp3": (
        "MP3",
        "ˌem piː ˈθriː",
        None,
        "abbr. MP3 音频格式；MP3 播放器",
        "n. a common digital audio file format; a player that plays such files",
        "He downloaded the lecture as an MP3 file for the trip.",
        "他把讲座下载成 MP3 文件，方便路上听。",
    ),
    "mp4": (
        "MP4",
        "ˌem piː ˈfɔː",
        "ˌem piː ˈfɔːr",
        "abbr. MP4 视频格式",
        "n. a common digital video file format",
        "Please export the video as an MP4 file before sharing it.",
        "分享视频前请先将其导出为 MP4 文件。",
    ),
    "pdf": (
        "PDF",
        "ˌpiː diː ˈef",
        None,
        "abbr. 便携式文档格式（Portable Document Format）",
        "n. a file format for documents that preserves their layout",
        "The teacher shared the reading list as a PDF.",
        "老师把阅读书目以 PDF 文件分享了出来。",
    ),
    "jpeg": (
        "JPEG",
        "ˈdʒeɪpeɡ",
        None,
        "abbr. 联合图像专家组；JPEG 图像格式",
        "n. a common format for compressed digital images",
        "The photo is saved in JPEG format to keep the file small.",
        "这张照片以 JPEG 格式保存，以减小文件体积。",
    ),
    "wav": (
        "WAV",
        "weɪv",
        None,
        "abbr. WAV 音频格式（Waveform Audio File Format）",
        "n. an uncompressed digital audio file format",
        "The studio records sound in WAV format for better quality.",
        "录音棚用 WAV 格式录音以获得更好的音质。",
    ),
    "usb": (
        "USB",
        "ˌjuː es ˈbiː",
        None,
        "abbr. 通用串行总线（Universal Serial Bus）",
        "n. a standard for connecting devices to a computer",
        "Bring a USB drive to copy the slides after class.",
        "带一个 U 盘，课后好拷贝课件。",
    ),
    "bluetooth": (
        "Bluetooth",
        "ˈbluːtuːθ",
        None,
        "n. 蓝牙（短距离无线通信技术）",
        "n. a short-range wireless technology for connecting devices",
        "You can connect the headphones to your laptop via Bluetooth.",
        "你可以通过蓝牙把耳机连接到笔记本电脑。",
    ),
    "covid": (
        "COVID",
        "ˈkəʊvɪd",
        "ˈkoʊvɪd",
        "n. 2019 冠状病毒病（COVID-19 的简称）",
        "n. an infectious disease caused by the SARS-CoV-2 virus",
        "The report compares the economic impact of COVID and other epidemics.",
        "这份报告比较了新冠和其他流行病的经济影响。",
    ),
    "covid-19": (
        "COVID-19",
        "ˌkəʊvɪd naɪnˈtiːn",
        "ˌkoʊvɪd naɪnˈtiːn",
        "n. 2019 冠状病毒病",
        "n. the disease caused by the SARS-CoV-2 virus, first identified in 2019",
        "COVID-19 changed the way many people work and study.",
        "新冠疫情改变了许多人的工作和学习方式。",
    ),
    "vlog": (
        "vlog",
        "vlɒɡ",
        "vlɑːɡ",
        "n. 视频博客；视频日志\nv. 拍视频博客",
        "n. a blog in which the posts are videos; v. to record such videos",
        "She records a short vlog about her daily study routine.",
        "她录了一段关于日常学习习惯的短视频博客。",
    ),
    "vlogger": (
        "vlogger",
        "ˈvlɒɡə(r)",
        "ˈvlɑːɡər",
        "n. 视频博主",
        "n. a person who regularly makes vlogs",
        "The young vlogger gained thousands of followers in a month.",
        "这位年轻的视频博主一个月内收获了大量粉丝。",
    ),
    "wechat": (
        "WeChat",
        "ˈwiːtʃæt",
        None,
        "n. 微信（腾讯公司的即时通讯软件）",
        "n. a Chinese instant messaging and social media app",
        "We often discuss the group project on WeChat.",
        "我们经常在微信上讨论小组作业。",
    ),
    "tiktok": (
        "TikTok",
        "ˈtɪktɒk",
        "ˈtɪktɑːk",
        "n. 抖音国际版（短视频平台）",
        "n. a short-video social media platform",
        "Many small shops use TikTok to promote their products.",
        "许多小商店用 TikTok 推广产品。",
    ),
    "ipad": (
        "iPad",
        "ˈaɪpæd",
        None,
        "n. 苹果平板电脑（iPad）",
        "n. a tablet computer made by Apple",
        "He takes notes on his iPad during the lecture.",
        "他上课时用 iPad 记笔记。",
    ),
    "javascript": (
        "JavaScript",
        "ˈdʒɑːvəskrɪpt",
        None,
        "n. JavaScript（网页脚本编程语言）",
        "n. a programming language commonly used to make web pages interactive",
        "This interactive chart is built with JavaScript.",
        "这个交互式图表是用 JavaScript 编写的。",
    ),
    "smartwatch": (
        "smartwatch",
        "ˈsmɑːtwɒtʃ",
        "ˈsmɑːrtwɑːtʃ",
        "n. 智能手表",
        "n. a wearable computer in the form of a watch",
        "The smartwatch can track your heart rate and sleep.",
        "这款智能手表可以监测心率和睡眠。",
    ),
    "u.s.": (
        "U.S.",
        "ˌjuː ˈes",
        None,
        "abbr. 美国（United States）",
        "n. the United States of America",
        "She is applying to several universities in the U.S.",
        "她正在申请美国的几所大学。",
    ),
    "u.k.": (
        "U.K.",
        "ˌjuː ˈkeɪ",
        None,
        "abbr. 英国（United Kingdom）",
        "n. the United Kingdom of Great Britain and Northern Ireland",
        "The U.K. and China have a long history of trade.",
        "英国和中国有着悠久的贸易往来历史。",
    ),
    "e.g.": (
        "e.g.",
        "ˌiː ˈdʒiː",
        None,
        "abbr. 例如（for example，拉丁语 exempli gratia）",
        "abbr. for example",
        "Many fruits, e.g. apples and oranges, are rich in vitamins.",
        "许多水果，例如苹果和橙子，都富含维生素。",
    ),
    "i.e.": (
        "i.e.",
        "ˌaɪ ˈiː",
        None,
        "abbr. 即；也就是说（that is，拉丁语 id est）",
        "abbr. that is",
        "The course is free for all students, i.e. anyone with a valid ID.",
        "这门课程对所有学生免费，也就是任何持有有效证件的人。",
    ),
    "a.m.": (
        "a.m.",
        "ˌeɪ ˈem",
        None,
        "abbr. 上午（ante meridiem）",
        "abbr. before noon",
        "The library opens at 8 a.m. on weekdays.",
        "图书馆工作日上午 8 点开门。",
    ),
    "p.m.": (
        "p.m.",
        "ˌpiː ˈem",
        None,
        "abbr. 下午（post meridiem）",
        "abbr. after noon",
        "Our first class starts at 2 p.m. this afternoon.",
        "我们今天下午的第一节课两点开始。",
    ),
}

# ---------------------------------------------------------------------------
# Modern senses / phonetics for existing legacy entries
# key -> dict with optional keys: word, phonetic_uk, phonetic_us, translation,
# en_definition, example, example_zh
# ---------------------------------------------------------------------------

MODERN_ENTRY_UPDATES: dict[str, dict[str, str | None]] = {
    "vr": {
        "phonetic_uk": "ˌviːˈɑː(r)",
        "phonetic_us": "ˌviːˈɑːr",
        "translation": "abbr. 虚拟现实（virtual reality）",
        "en_definition": "abbr. virtual reality",
        "example": "Students used VR headsets to visit the ancient city.",
        "example_zh": "学生们戴着虚拟现实头显参观这座古城。",
    },
    "ar": {
        "phonetic_uk": "ˌeɪˈɑː(r)",
        "phonetic_us": "ˌeɪˈɑːr",
        "translation": "abbr. 增强现实（augmented reality）\n[计] 应收款（accounts receivable）",
        "en_definition": "abbr. augmented reality",
        "example": "The app uses AR to place virtual furniture in your room.",
        "example_zh": "这款应用用增强现实技术把虚拟家具摆进你的房间。",
    },
    "offline": {
        "phonetic_uk": "ˌɒfˈlaɪn",
        "phonetic_us": "ˌɔːfˈlaɪn",
        "translation": "adj. 离线的；脱机的；未联网的\nadv. 离线地；脱机地",
        "en_definition": "adj. not connected to the internet; adv. while not connected",
        "example": "The app works offline, so you can study on the subway.",
        "example_zh": "这款应用可以离线使用，所以你能在地铁上学习。",
    },
    "startup": {
        "phonetic_uk": "ˈstɑːtʌp",
        "phonetic_us": "ˈstɑːrtʌp",
        "translation": "n. 初创公司；新创企业\n[计] 启动；启动项",
        "en_definition": "n. a newly established business, especially in technology",
        "example": "The startup raised money to develop a new learning app.",
        "example_zh": "这家初创公司融资开发一款新的学习应用。",
    },
    "blog": {
        "phonetic_uk": "blɒɡ",
        "phonetic_us": "blɑːɡ",
        "translation": "n. 博客；网络日志\nv. 写博客",
        "en_definition": "n. a personal website with regular posts; v. to write such posts",
    },
    "google": {
        "phonetic_uk": "ˈɡuːɡl",
        "phonetic_us": "ˈɡuːɡl",
        "translation": "v. 用谷歌搜索\nn. 谷歌（Google 公司）",
        "en_definition": "v. to search for information on the internet using Google",
    },
    "iphone": {
        "word": "iPhone",
        "phonetic_uk": "ˈaɪfəʊn",
        "phonetic_us": "ˈaɪfoʊn",
        "translation": "n. 苹果手机（iPhone）",
        "en_definition": "n. a smartphone designed and sold by Apple",
    },
    "pc": {
        "phonetic_uk": "ˌpiː ˈsiː",
        "phonetic_us": "ˌpiː ˈsiː",
        "translation": "n. 个人电脑（personal computer）",
        "en_definition": "n. a personal computer",
    },
    "python": {
        "phonetic_uk": "ˈpaɪθɒn",
        "phonetic_us": "ˈpaɪθɑːn",
        "translation": "n. 蟒蛇；Python（编程语言）",
        "en_definition": "n. a large snake; Python, a popular programming language",
    },
    "java": {
        "phonetic_uk": "ˈdʒɑːvə",
        "phonetic_us": "ˈdʒɑːvə",
        "translation": "n. Java（编程语言）\nn. 爪哇（印度尼西亚岛屿）；爪哇咖啡",
        "en_definition": "n. a programming language; Java, an island in Indonesia",
    },
    "android": {
        "phonetic_uk": "ˈændrɔɪd",
        "phonetic_us": "ˈændrɔɪd",
        "translation": "n. 安卓（Android 操作系统）；机器人",
        "en_definition": "n. a robot with a human appearance; Android, a mobile operating system",
    },
    "html": {
        "phonetic_uk": "ˌeɪtʃ tiː em ˈel",
        "phonetic_us": "ˌeɪtʃ tiː em ˈel",
        "translation": "abbr. 超文本标记语言（Hypertext Markup Language）",
        "en_definition": "n. the standard markup language for creating web pages",
        "example": "Every web page is written in HTML.",
        "example_zh": "每个网页都是用 HTML 编写的。",
    },
    "css": {
        "phonetic_uk": "ˌsiː es ˈes",
        "phonetic_us": "ˌsiː es ˈes",
        "translation": "abbr. 层叠样式表（Cascading Style Sheets）",
        "en_definition": "n. a style sheet language used to describe the presentation of web pages",
        "example": "CSS controls the colors and layout of a web page.",
        "example_zh": "CSS 控制网页的颜色和布局。",
    },
    "sql": {
        "phonetic_uk": "ˌes kjuː ˈel",
        "phonetic_us": "ˌes kjuː ˈel",
        "translation": "abbr. 结构化查询语言（Structured Query Language）",
        "en_definition": "n. a language for managing and querying relational databases",
    },
    "api": {
        "phonetic_uk": "ˌeɪ piː ˈaɪ",
        "phonetic_us": "ˌeɪ piː ˈaɪ",
        "translation": "abbr. 应用程序编程接口（Application Programming Interface）\n[经] 美国石油协会（American Petroleum Institute）",
        "en_definition": "n. a set of rules that allows software programs to communicate",
        "example": "The app gets weather data through a public API.",
        "example_zh": "这款应用通过公共 API 获取天气数据。",
    },
    "url": {
        "phonetic_uk": "ˌjuː ɑː ˈel",
        "phonetic_us": "ˌjuː ɑːr ˈel",
        "translation": "abbr. 统一资源定位符（Uniform Resource Locator）",
        "en_definition": "n. the address of a web page on the internet",
        "example": "Copy the URL and paste it into your browser.",
        "example_zh": "复制这个网址并粘贴到浏览器中。",
    },
    "http": {
        "phonetic_uk": "ˌeɪtʃ tiː tiː ˈpiː",
        "phonetic_us": "ˌeɪtʃ tiː tiː ˈpiː",
        "translation": "abbr. 超文本传输协议（Hypertext Transfer Protocol）",
        "en_definition": "n. the protocol used to transfer web pages over the internet",
        "example": "HTTP is used to transfer web pages over the internet.",
        "example_zh": "HTTP 用于在互联网上传输网页。",
    },
    "https": {
        "word": "HTTPS",
        "phonetic_uk": "ˌeɪtʃ tiː tiː piː ˈes",
        "phonetic_us": "ˌeɪtʃ tiː tiː piː ˈes",
        "translation": "abbr. 超文本传输安全协议（Hypertext Transfer Protocol Secure）",
        "en_definition": "n. the secure version of HTTP that encrypts data",
        "example": "Always check that the site uses HTTPS before entering your password.",
        "example_zh": "输入密码前，务必确认网站使用的是 HTTPS。",
    },
    "png": {
        "word": "PNG",
        "phonetic_uk": "ˌpiː en ˈdʒiː",
        "phonetic_us": "ˌpiː en ˈdʒiː",
        "translation": "abbr. 便携式网络图形（Portable Network Graphics）",
        "en_definition": "n. a common image file format that supports transparent backgrounds",
        "example": "Save the icon as a PNG with a transparent background.",
        "example_zh": "把图标保存为透明背景的 PNG 图片。",
    },
    "gpt": {
        "phonetic_uk": "ˌdʒiː piː ˈtiː",
        "phonetic_us": "ˌdʒiː piː ˈtiː",
        "translation": "abbr. 生成式预训练模型（Generative Pre-trained Transformer）",
        "en_definition": "n. a family of large language models developed by OpenAI",
        "example": "GPT models are widely used in chatbots and writing tools.",
        "example_zh": "GPT 模型被广泛应用于聊天机器人和写作工具中。",
    },
    "email": {
        "phonetic_uk": "ˈiːmeɪl",
        "phonetic_us": "ˈiːmeɪl",
        "translation": "n. 电子邮件；电子邮件系统\nv. 发电子邮件",
    },
}

# Existing examples with awkward machine translations worth fixing.
EXAMPLE_TEXT_FIXES: dict[str, tuple[str, str]] = {
    "iphone": (
        "The iPhone is an extraordinary cell phone.",
        "iPhone 是一款非常出色的手机。",
    ),
    "python": (
        "GCC is a compiler while Python is an interpreter.",
        "GCC 是一个编译器，而 Python 是一个解释器。",
    ),
    "java": (
        "The programming language Java is highly versatile.",
        "Java 这种编程语言用途非常广泛。",
    ),
}

# ---------------------------------------------------------------------------
# Contractions
# ---------------------------------------------------------------------------

CONTRACTION_ENTRIES: dict[str, tuple[str, str, str | None, str, str, str, str]] = {
    "mustn't": (
        "mustn't",
        "ˈmʌsnt",
        None,
        "(= must not) 不可以；禁止；一定不要",
        "contraction of must not",
        "You mustn't touch the exhibits in the museum.",
        "你绝不能在博物馆里触摸展品。",
    ),
    "needn't": (
        "needn't",
        "ˈniːdnt",
        None,
        "(= need not) 不必；不需要",
        "contraction of need not",
        "You needn't bring anything; we have everything ready.",
        "你不必带任何东西，我们都准备好了。",
    ),
    "mightn't": (
        "mightn't",
        "ˈmaɪtnt",
        None,
        "(= might not) 可能不；也许不",
        "contraction of might not",
        "She mightn't agree with the plan, so let's ask her first.",
        "她可能不同意这个计划，我们先问问她吧。",
    ),
    "oughtn't": (
        "oughtn't",
        "ˈɔːtnt",
        None,
        "(= ought not) 不应该",
        "contraction of ought not",
        "You oughtn't to skip breakfast on exam day.",
        "考试当天你不应该不吃早饭。",
    ),
    "there's": (
        "there's",
        "ðeəz",
        "ðerz",
        "(= there is / there has) 有；存在",
        "contraction of there is or there has",
        "There's a small library near the station.",
        "车站附近有一家小图书馆。",
    ),
}

CONTRACTION_UPDATES: dict[str, dict[str, str | None]] = {
    "shan't": {
        "phonetic_uk": "ʃɑːnt",
        "phonetic_us": "ʃænt",
        "translation": "(= shall not) 不会；将不；不应该",
        "en_definition": "contraction of shall not",
        "example": "I shan't be late again.",
        "example_zh": "我不会再迟到了。",
    },
}

# ---------------------------------------------------------------------------
# Bilingual examples for core entries that previously had none
# key -> (en, zh)
# ---------------------------------------------------------------------------

CORE_EXAMPLES: dict[str, tuple[str, str]] = {
    "inspire": (
        "Her speech inspired many students to volunteer in their community.",
        "她的演讲激励了许多学生去社区做志愿者。",
    ),
    "negotiate": (
        "The two companies are negotiating a new contract this week.",
        "这两家公司本周正在就一份新合同进行谈判。",
    ),
    "acquisition": (
        "The acquisition of the small startup gave the company new technology.",
        "收购这家小型初创公司为公司带来了新技术。",
    ),
    "alliance": (
        "The two universities formed an alliance to share research resources.",
        "两所大学结成联盟，共享研究资源。",
    ),
    "boost": (
        "Regular exercise can boost both your energy and your mood.",
        "经常锻炼既能提升精力，也能改善心情。",
    ),
    "cite": (
        "The report cites several studies to support its main argument.",
        "这份报告引用了几项研究来支持其主要论点。",
    ),
    "compensation": (
        "The workers received fair compensation for the extra hours they worked.",
        "工人们因加班获得了合理的补偿。",
    ),
    "compose": (
        "The committee is composed of teachers, students, and parents.",
        "委员会由教师、学生和家长组成。",
    ),
    "comprehensive": (
        "The course offers a comprehensive introduction to modern economics.",
        "这门课程全面介绍了现代经济学。",
    ),
    "controversy": (
        "The new policy sparked controversy among local residents.",
        "这项新政策在当地居民中引发了争议。",
    ),
    "coverage": (
        "The event received wide media coverage across the country.",
        "这一事件在全国范围内得到了广泛的媒体报道。",
    ),
    "dominant": (
        "The company has become a dominant player in the smartphone market.",
        "这家公司已成为智能手机市场的主导者。",
    ),
    "enhance": (
        "Adding examples can enhance the clarity of your explanation.",
        "添加例子可以提高你解释的清晰度。",
    ),
    "enterprise": (
        "Small enterprises often struggle to obtain loans from banks.",
        "小型企业往往难以从银行获得贷款。",
    ),
    "establishment": (
        "The establishment of the new library took nearly three years.",
        "新图书馆的建成用了将近三年时间。",
    ),
    "exposure": (
        "Long exposure to sunlight can damage your skin.",
        "长时间暴露在阳光下会损伤皮肤。",
    ),
    "fierce": (
        "Competition among online retailers has become increasingly fierce.",
        "网络零售商之间的竞争变得越来越激烈。",
    ),
    "flexible": (
        "A flexible schedule allows employees to balance work and family.",
        "灵活的工作时间安排让员工能够平衡工作和家庭。",
    ),
    "margin": (
        "The team won the match by a narrow margin of two points.",
        "这支队伍以两分的微弱优势赢得了比赛。",
    ),
    "mechanism": (
        "The body has a natural mechanism for repairing damaged cells.",
        "人体有一套修复受损细胞的自然机制。",
    ),
    "notion": (
        "He rejected the notion that success depends only on luck.",
        "他不认同成功只靠运气这种观念。",
    ),
    "overwhelming": (
        "The evidence against the suspect was overwhelming.",
        "不利于嫌疑人的证据是压倒性的。",
    ),
    "perspective": (
        "Traveling abroad gave her a new perspective on her own culture.",
        "出国旅行让她对自己的文化有了新的看法。",
    ),
    "provision": (
        "The contract includes a provision for early termination.",
        "合同中包含一项关于提前终止的条款。",
    ),
    "provoke": (
        "His careless remarks provoked an angry response from the audience.",
        "他不慎的言论激起了观众的愤怒反应。",
    ),
    "rally": (
        "Thousands of supporters gathered at the rally in the city center.",
        "数千名支持者聚集在市中心的集会上。",
    ),
    "segment": (
        "This product is aimed at the younger segment of the market.",
        "这款产品面向的是市场上较年轻的消费群体。",
    ),
    "subsequent": (
        "The first meeting was short, but subsequent discussions were much longer.",
        "第一次会议很短，但随后的讨论要长得多。",
    ),
    "superb": (
        "The hotel offers superb views of the lake and the mountains.",
        "这家酒店享有湖泊和山脉的绝佳景色。",
    ),
    "tide": (
        "The fishermen returned to the shore before the tide came in.",
        "渔民们在涨潮前回到了岸边。",
    ),
    "undermine": (
        "Constant criticism can undermine a child's confidence.",
        "不断的批评会削弱孩子的自信心。",
    ),
    "vessel": (
        "The fishing vessel returned to port after a long voyage.",
        "这艘渔船在长途航行后返回了港口。",
    ),
    "youngster": (
        "The youngster spent the whole afternoon practicing the piano.",
        "这个少年整个下午都在练钢琴。",
    ),
    "abrupt": (
        "The meeting came to an abrupt end when the power went out.",
        "停电使会议突然中断。",
    ),
    "acceptance": (
        "Her acceptance into the graduate program delighted the whole family.",
        "她被研究生项目录取，全家人都很高兴。",
    ),
    "accordingly": (
        "Please read the instructions carefully and act accordingly.",
        "请仔细阅读说明并据此行事。",
    ),
    "adverse": (
        "The medicine may have adverse effects on some patients.",
        "这种药物可能对某些患者产生不良反应。",
    ),
    "aesthetic": (
        "The building combines practical function with aesthetic appeal.",
        "这座建筑将实用功能与审美吸引力结合在一起。",
    ),
    "affirm": (
        "The spokesperson affirmed the company's commitment to quality.",
        "发言人重申了公司对质量的承诺。",
    ),
    "agony": (
        "He was in agony after twisting his ankle during the game.",
        "他在比赛中扭伤脚踝后痛苦不堪。",
    ),
    "allocate": (
        "The school allocated more funds to the science department this year.",
        "学校今年向科学系分配了更多资金。",
    ),
    "ancestor": (
        "Our ancestors built these stone bridges hundreds of years ago.",
        "我们的祖先在几百年前建造了这些石桥。",
    ),
    "assert": (
        "The author asserts that reading widely improves writing skills.",
        "作者断言广泛阅读能提高写作能力。",
    ),
    "assurance": (
        "The manager gave us assurance that the problem would be solved.",
        "经理向我们保证问题会得到解决。",
    ),
    "biography": (
        "She is writing a biography of a famous scientist.",
        "她正在写一位著名科学家的传记。",
    ),
    "bleak": (
        "The future looked bleak for the small factory until new orders arrived.",
        "在新订单到来之前，这家小工厂的前景看起来十分黯淡。",
    ),
    "bold": (
        "It was a bold decision to start a business right after graduation.",
        "毕业后立刻创业是一个大胆的决定。",
    ),
    "bonus": (
        "Employees received a year-end bonus for their hard work.",
        "员工们因努力工作获得了年终奖金。",
    ),
    "boycott": (
        "Consumers threatened to boycott the brand over its environmental record.",
        "消费者威胁要因该品牌的环境记录而抵制它。",
    ),
    "brutal": (
        "The team suffered a brutal defeat in the final match.",
        "这支队伍在决赛中遭遇了惨败。",
    ),
    "bulk": (
        "The bulk of the work was completed before the deadline.",
        "大部分工作都在截止日期前完成了。",
    ),
    "bundle": (
        "She tied the old magazines into a neat bundle.",
        "她把旧杂志捆成了整齐的一捆。",
    ),
    "bypass": (
        "The new road allows drivers to bypass the busy town center.",
        "新修的公路让司机可以绕过繁忙的市中心。",
    ),
    "canvas": (
        "The artist stretched a fresh canvas onto the wooden frame.",
        "画家把一块新画布绷到木框上。",
    ),
    "capitalism": (
        "The book examines the history and limits of capitalism.",
        "这本书探讨了资本主义的历史与局限。",
    ),
    "casual": (
        "He wore casual clothes to the informal meeting.",
        "他穿着便装去参加那场非正式会议。",
    ),
    "catastrophe": (
        "The flood was a catastrophe for farmers in the region.",
        "这场洪水对该地区的农民来说是一场灾难。",
    ),
    "cereal": (
        "She usually has a bowl of cereal and milk for breakfast.",
        "她早餐通常吃一碗麦片加牛奶。",
    ),
    "characterize": (
        "The region is characterized by mild winters and hot summers.",
        "这个地区的特点是冬季温和、夏季炎热。",
    ),
    "chorus": (
        "The audience joined in the chorus at the end of the song.",
        "歌曲结尾时，观众也跟着一起唱起了副歌。",
    ),
    "chronic": (
        "Chronic stress can affect both physical and mental health.",
        "长期压力会影响身心健康。",
    ),
    "circular": (
        "The building has a circular courtyard in the middle.",
        "这座建筑中间有一个圆形的庭院。",
    ),
    "circulate": (
        "Rumors about the merger began to circulate among employees.",
        "关于合并的谣言开始在员工中流传。",
    ),
    "cluster": (
        "A cluster of small shops stands near the railway station.",
        "火车站附近有一群小商店。",
    ),
    "collision": (
        "The collision between the two trucks blocked the highway for hours.",
        "两辆卡车相撞，导致高速公路堵塞了数小时。",
    ),
    "comparable": (
        "The two laptops have comparable performance but very different prices.",
        "这两台笔记本电脑性能相当，但价格差别很大。",
    ),
    "compassion": (
        "The nurse treated every patient with patience and compassion.",
        "这位护士以耐心和同情心对待每一位病人。",
    ),
    "compatible": (
        "This software is compatible with most operating systems.",
        "这款软件与大多数操作系统兼容。",
    ),
    "compelling": (
        "The documentary tells a compelling story about ordinary people.",
        "这部纪录片讲述了一个关于普通人的动人故事。",
    ),
    "consensus": (
        "After a long debate, the group finally reached a consensus.",
        "经过长时间的辩论，小组终于达成了共识。",
    ),
    "consequently": (
        "He missed the train and consequently arrived late for the interview.",
        "他没赶上火车，因此面试迟到了。",
    ),
    "conservation": (
        "Water conservation is essential in areas with dry climates.",
        "在气候干燥的地区，节约用水至关重要。",
    ),
    "conserve": (
        "Turning off the lights helps conserve energy at home.",
        "随手关灯有助于家庭节约能源。",
    ),
    "contend": (
        "Some researchers contend that the theory needs more evidence.",
        "一些研究人员认为这一理论需要更多证据。",
    ),
    "continual": (
        "The continual noise from the street made it hard to concentrate.",
        "街上持续不断的噪音让人难以集中注意力。",
    ),
    "coordinate": (
        "She was asked to coordinate the volunteers during the event.",
        "她被要求在活动期间协调志愿者。",
    ),
    "courtesy": (
        "The staff treated every guest with great courtesy.",
        "工作人员非常有礼貌地对待每一位客人。",
    ),
    "crude": (
        "The country's economy depends heavily on crude oil exports.",
        "这个国家的经济严重依赖原油出口。",
    ),
    "cultivate": (
        "Reading every day helps cultivate a habit of critical thinking.",
        "每天阅读有助于培养批判性思维的习惯。",
    ),
    "curriculum": (
        "The school updated its curriculum to include more computer science.",
        "学校更新了课程设置，加入了更多计算机科学内容。",
    ),
    "cushion": (
        "The soft cushion made the old chair much more comfortable.",
        "柔软的垫子让这把旧椅子舒服多了。",
    ),
    "dairy": (
        "Local farmers supply fresh dairy products to the nearby town.",
        "当地农民向附近的城镇供应新鲜的乳制品。",
    ),
    "dedicate": (
        "She decided to dedicate her career to environmental protection.",
        "她决定将职业生涯奉献给环境保护。",
    ),
    "deduct": (
        "The company deducts taxes directly from employees' salaries.",
        "公司直接从员工工资中扣除税款。",
    ),
    "deficiency": (
        "A lack of vitamin D can lead to a nutritional deficiency.",
        "缺乏维生素 D 可能导致营养缺乏。",
    ),
    "defy": (
        "The athlete managed to defy expectations and win the gold medal.",
        "这位运动员成功打破了外界的预期，赢得了金牌。",
    ),
    "denial": (
        "His denial of the charges surprised everyone in the room.",
        "他对指控的否认让在场所有人都感到意外。",
    ),
    "dense": (
        "The city has a dense network of buses and subways.",
        "这座城市拥有密集的公交和地铁网络。",
    ),
    "descend": (
        "The plane began to descend slowly toward the runway.",
        "飞机开始缓缓下降，朝跑道飞去。",
    ),
    "devise": (
        "The engineers devised a simple solution to reduce energy waste.",
        "工程师们想出了一个减少能源浪费的简单方案。",
    ),
    "differentiate": (
        "It is important to differentiate between fact and opinion.",
        "区分事实和观点很重要。",
    ),
    "dimension": (
        "The problem has a moral dimension that we cannot ignore.",
        "这个问题有一个我们不能忽视的道德层面。",
    ),
    "displace": (
        "The new highway displaced dozens of families from their homes.",
        "新公路使数十户家庭被迫离开家园。",
    ),
    "distort": (
        "The loud speaker distorted the singer's voice.",
        "扬声器让歌手的声音失真了。",
    ),
    "divert": (
        "The company diverted more resources to product research.",
        "公司将更多资源转向了产品研究。",
    ),
    "dose": (
        "The doctor advised him to take a lower dose of the medicine.",
        "医生建议他服用剂量较小的药。",
    ),
    "durable": (
        "These boots are durable enough for years of hiking.",
        "这双靴子足够耐穿，可以徒步好几年。",
    ),
    "duration": (
        "Students must stay in the library for the full duration of the exam.",
        "考试期间学生必须全程待在图书馆。",
    ),
    "dynamic": (
        "The city has a dynamic economy driven by technology and trade.",
        "这座城市拥有由科技和贸易驱动的充满活力的经济。",
    ),
    "elite": (
        "Only a small elite of top students received the scholarship.",
        "只有一小批顶尖学生中的精英获得了奖学金。",
    ),
    "enforce": (
        "The police are responsible for enforcing traffic laws.",
        "警察负责执行交通法规。",
    ),
    "entity": (
        "The subsidiary operates as a separate legal entity.",
        "该子公司作为独立的法律实体运营。",
    ),
    "escalate": (
        "A small argument can quickly escalate into a serious conflict.",
        "一场小争论可能迅速升级为严重冲突。",
    ),
    "esteem": (
        "The professor is held in high esteem by her colleagues.",
        "这位教授受到同事们的高度尊敬。",
    ),
    "evaluate": (
        "Teachers evaluate students' progress through regular tests and projects.",
        "教师通过定期测试和项目来评估学生的进步。",
    ),
    "evoke": (
        "The old photograph evoked memories of her childhood.",
        "这张老照片唤起了她对童年的回忆。",
    ),
    "exceptional": (
        "Her performance in the competition was truly exceptional.",
        "她在比赛中的表现确实非凡。",
    ),
    "exclusive": (
        "The magazine published an exclusive interview with the author.",
        "这家杂志刊登了对这位作者的独家采访。",
    ),
    "exert": (
        "Parents exert a strong influence on their children's habits.",
        "父母对孩子的习惯有着很大的影响。",
    ),
    "expertise": (
        "The project needs someone with expertise in data analysis.",
        "这个项目需要一位在数据分析方面有专长的人。",
    ),
    "explicit": (
        "The instructions were explicit about how to handle the samples.",
        "说明书明确说明了如何处理这些样本。",
    ),
    "explosive": (
        "The factory stores explosive materials in a separate building.",
        "这家工厂把易爆材料存放在单独的建筑里。",
    ),
    "feast": (
        "The whole village gathered for a feast to celebrate the harvest.",
        "全村人聚在一起，用盛宴庆祝丰收。",
    ),
    "formidable": (
        "The young team faced a formidable opponent in the semifinal.",
        "这支年轻的队伍在半决赛中遇到了强大的对手。",
    ),
}

# ---------------------------------------------------------------------------
# Additional multi-sense examples (same shape as v4 CURATED_MULTI_EXAMPLES)
# key -> list of (pos, sense, en, zh)
# ---------------------------------------------------------------------------

MULTI_EXAMPLES: dict[str, list[tuple[str, str, str, str]]] = {
    "take": [
        ("v.", "拿/取", "Please take a pen and write down your name.", "请拿一支笔写下你的名字。"),
        ("v.", "花费（时间）", "It takes about twenty minutes to walk to the station.", "步行到车站大约需要二十分钟。"),
        ("v.", "乘坐/采用", "We usually take the subway to work.", "我们通常乘地铁上班。"),
    ],
    "make": [
        ("v.", "制作", "She made a cake for her mother's birthday.", "她为母亲的生日做了一个蛋糕。"),
        ("v.", "使得", "The news made everyone in the room happy.", "这个消息让房间里的每个人都很高兴。"),
        ("v.", "赚得", "He makes a living by teaching English online.", "他靠在线教英语谋生。"),
    ],
    "get": [
        ("v.", "得到", "I got a letter from my old friend yesterday.", "我昨天收到了老朋友的一封信。"),
        ("v.", "到达", "What time did you get home last night?", "你昨晚几点到家的？"),
        ("v.", "变得", "It gets cold quickly after sunset in autumn.", "秋天日落后天气很快就变冷了。"),
    ],
    "give": [
        ("v.", "给", "She gave me a book on her way out.", "她出去时递给我一本书。"),
        ("v.", "举办", "The school will give a concert next Friday.", "学校下周五将举办一场音乐会。"),
        ("v.", "提供", "The website gives useful advice for new learners.", "这个网站为初学者提供有用的建议。"),
    ],
    "find": [
        ("v.", "找到", "I finally found my keys under the sofa.", "我终于在沙发下面找到了钥匙。"),
        ("v.", "发现/发觉", "Many students find the grammar rules hard to remember.", "许多学生觉得语法规则很难记。"),
        ("n.", "发现物", "The ancient coin was an important find for the museum.", "这枚古币对博物馆来说是一个重要发现。"),
    ],
    "keep": [
        ("v.", "保持", "Please keep quiet while the exam is in progress.", "考试进行期间请保持安静。"),
        ("v.", "保存/保留", "You can keep the book until next week.", "这本书你可以保留到下周。"),
        ("v.", "遵守", "Everyone should keep the promise they made.", "每个人都应该遵守自己许下的诺言。"),
    ],
    "look": [
        ("v.", "看", "Look at the map before you choose a route.", "选路线之前先看看地图。"),
        ("v.", "看起来", "You look tired after the long journey.", "长途旅行后你看起来很累。"),
        ("n.", "表情/外观", "A serious look appeared on his face.", "他脸上露出了严肃的表情。"),
    ],
    "come": [
        ("v.", "来", "My cousin will come to visit us this weekend.", "我表弟这个周末会来看我们。"),
        ("v.", "出现/发生", "Opportunities come when you are prepared.", "机会会在你有准备的时候出现。"),
        ("v.", "达到", "The total cost comes to about five hundred yuan.", "总费用大约达到五百元。"),
    ],
    "go": [
        ("v.", "去", "We plan to go hiking on Saturday morning.", "我们计划周六早上去徒步。"),
        ("v.", "变得", "The milk will go bad if you leave it outside.", "牛奶放在外面会变坏。"),
        ("v.", "运行/进行", "The meeting went smoothly from start to finish.", "会议从头到尾进行得很顺利。"),
    ],
    "put": [
        ("v.", "放置", "Please put the books back on the shelf.", "请把书放回书架上。"),
        ("v.", "表达", "Try to put your idea in simple words.", "试着用简单的话表达你的想法。"),
        ("v.", "施加", "The new rules put pressure on small businesses.", "新规定给小企业带来了压力。"),
    ],
    "tell": [
        ("v.", "告诉", "Can you tell me where the nearest bank is?", "你能告诉我最近的银行在哪里吗？"),
        ("v.", "分辨", "It is hard to tell the twins apart.", "很难分辨这对双胞胎。"),
        ("v.", "讲述", "Grandpa told us a story about his childhood.", "爷爷给我们讲了一个他童年的故事。"),
    ],
    "see": [
        ("v.", "看见", "From the window, you can see the whole lake.", "从窗户可以看到整个湖面。"),
        ("v.", "明白", "I see what you mean, but I still disagree.", "我明白你的意思，但我仍然不同意。"),
        ("v.", "会见", "I will see the doctor tomorrow morning.", "我明天上午要去看医生。"),
    ],
    "think": [
        ("v.", "认为", "I think the plan needs more discussion.", "我认为这个计划需要更多讨论。"),
        ("v.", "思考", "Take a moment to think before you answer.", "回答之前花点时间思考一下。"),
        ("n.", "想法/考虑", "Let me have a think about your suggestion.", "让我考虑一下你的建议。"),
    ],
    "use": [
        ("v.", "使用", "You can use this dictionary offline.", "你可以离线使用这本词典。"),
        ("n.", "用途", "This tool has many uses in daily life.", "这个工具在日常生活中用途广泛。"),
        ("v.", "消耗", "The new machine uses much less electricity.", "这台新机器耗电少得多。"),
    ],
    "try": [
        ("v.", "尝试", "Try to finish the task before noon.", "尽量在中午前完成任务。"),
        ("v.", "试用/试穿", "You should try on the shoes before buying them.", "买鞋之前应该先试穿一下。"),
        ("n.", "尝试", "It was a good try, even though you failed.", "虽然失败了，但这是一次很好的尝试。"),
    ],
    "ask": [
        ("v.", "询问", "She asked the teacher a question after class.", "课后她向老师问了一个问题。"),
        ("v.", "请求", "He asked his neighbor for help with the boxes.", "他请邻居帮忙搬箱子。"),
        ("v.", "邀请", "They asked us to join their dinner party.", "他们邀请我们参加他们的晚宴。"),
    ],
    "feel": [
        ("v.", "感觉", "I feel much better after a good night's sleep.", "睡了个好觉后我感觉好多了。"),
        ("v.", "摸起来", "The cloth feels soft and smooth.", "这块布摸起来柔软光滑。"),
        ("n.", "触感/感觉", "The room has a warm, homely feel.", "这个房间有一种温馨、像家一样的感觉。"),
    ],
    "help": [
        ("v.", "帮助", "Could you help me carry this heavy box?", "你能帮我搬这个重箱子吗？"),
        ("n.", "帮助", "Thank you for your help with the project.", "感谢你在这个项目上的帮助。"),
        ("v.", "有助于", "Reading aloud helps improve pronunciation.", "大声朗读有助于改善发音。"),
    ],
    "bring": [
        ("v.", "带来", "Please bring your notebook to tomorrow's class.", "请把笔记本带到明天的课堂上。"),
        ("v.", "引起/导致", "The rain brought cooler weather to the city.", "这场雨给城市带来了更凉爽的天气。"),
        ("v.", "使处于", "Her words brought tears to his eyes.", "她的话让他热泪盈眶。"),
    ],
    "pay": [
        ("v.", "支付", "You can pay for the tickets online.", "你可以在网上支付票款。"),
        ("n.", "薪水", "The job offers good pay and flexible hours.", "这份工作薪水不错，工作时间也灵活。"),
        ("v.", "值得", "It pays to check your work before handing it in.", "交作业前检查一遍是值得的。"),
    ],
}
