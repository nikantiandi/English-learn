# 离线词典历史迁移脚本（v1 → v7）

本目录归档了内置离线词典 `assets/dictionary/offline_dict.sqlite.gz` 从 `v1` 演进到 `v7` 的全部构建与清洗脚本及 curated 数据表，使 `tool/` 根目录仅保留当前日常使用的运维与构建脚本。

## 校验当前内置词典

在 `d:\English-learn\app` 下直接运行（当词典已处于 `v7` 时为只读幂等校验，不会改写压缩包）：

```bash
python tool/dict_migrations/build_offline_dict.py
```

## 阶段一览

- `v1 → v2`：`clean_offline_dict.py`
- `v2 → v3`：`enrich_offline_dict_v3.py` + `dict_v3_data.py`
- `v3 → v4`：`upgrade_offline_dict_v4.py` + `dict_v4_data.py`
- `v4 → v5`：`fix_offline_dict_v5.py`
- `v5 → v6`：`enhance_offline_dict_v6.py` + `dict_v6_data.py`
- `v6 → v7`：`upgrade_offline_dict_v7.py` + `dict_v7_data.py`
