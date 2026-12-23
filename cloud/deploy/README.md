# English-learn 个人云服务部署指南（Ubuntu + systemd）

本目录提供一套单进程、低内存（常驻约 50–70 MB）的个人云端同步与手机复习服务，专为 2 核 2G 云服务器设计。

## 一键部署 / 升级

在你的 Ubuntu 服务器上执行：

```bash
# 方式 1：如果服务器直接拉取 GitHub 仓库
git clone https://github.com/nikantiandi/English-learn.git /tmp/English-learn
sudo bash /tmp/English-learn/cloud/deploy/install.sh

# 后续升级只需：
cd /tmp/English-learn && git pull && sudo bash cloud/deploy/install.sh
```

> 首次运行会自动生成一个高强度随机访问密钥并写入 `/opt/english-learn-cloud/.env`（权限 `600`），终端会打印一次供你复制到 Windows 桌面端和手机浏览器。再次运行升级脚本会**保留原有密钥和所有备份数据**。

## 常用运维命令

```bash
# 查看运行状态与内存占用
systemctl status english-learn-cloud

# 查看实时日志
journalctl -u english-learn-cloud -f

# 重启服务
sudo systemctl restart english-learn-cloud

# 查看个人访问密钥
sudo cat /opt/english-learn-cloud/.env
```

## 安全建议

- 阿里云安全组仅需放行 `22`（SSH）和 `8765`（本服务），后续若绑定域名加 HTTPS 可改由 Nginx/Caddy 反向代理 `127.0.0.1:8765`。
- 建议在阿里云费用中心设置月度预算告警（如 20 元），避免按量带宽出现异常扣费。
