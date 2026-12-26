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

> 首次运行会创建专用低权限系统用户 `english-learn`，默认仅监听 `127.0.0.1:8765`，并自动生成高强度随机注册邀请码写入 `/opt/english-learn-cloud/.env`（权限 `640`，属组 `english-learn`），终端会打印一次供你注册首个账号。再次运行升级脚本会**保留原有配置、邀请码和所有备份数据**。

## 配置 HTTPS 反向代理（强烈建议）

密码、Token 与学习数据**禁止在公网走明文 HTTP**。推荐用 Caddy 自动申请并续期 TLS 证书：

```caddyfile
sync.your-domain.example {
    reverse_proxy 127.0.0.1:8765
}
```

如果使用 Nginx，请转发 `X-Forwarded-Proto` 与 `X-Forwarded-For`（`.env` 中需设 `ENGLISH_LEARN_CLOUD_TRUST_PROXY=true`），并确保仅通过 `443` 端口对外暴露，关闭公网直接访问 `8765`。

## 常用运维命令

```bash
# 查看运行状态与内存占用
systemctl status english-learn-cloud

# 查看实时日志
journalctl -u english-learn-cloud -f

# 重启服务
sudo systemctl restart english-learn-cloud

# 查看服务端配置与邀请码
sudo cat /opt/english-learn-cloud/.env
```

## 安全建议

- 仅放行 `22`（SSH）和 `443`（HTTPS，反向代理入口）；完成反向代理前不要对公网放行明文 `8765`。
- 公开部署务必保持 `ENGLISH_LEARN_CLOUD_ALLOW_REGISTER=false`，或设置强随机 `ENGLISH_LEARN_CLOUD_INVITE_CODE`。
- 建议注册完管理员账号后关闭注册或立即轮换邀请码，避免账号抢注与配额滥用。
- 建议在云厂商费用中心设置月度预算告警，避免按量带宽异常扣费。
