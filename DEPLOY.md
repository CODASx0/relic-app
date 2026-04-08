# RelicClaw — 构建 & 部署手册

用 Xcode 26 toolchain 交叉编译 Objective-C app 到 iOS 6 armv7 越狱设备。

## 前置依赖

```bash
brew install libimobiledevice  # 提供 iproxy 工具
brew install sshpass            # SSH 自动输入密码（或手动输入 alpine）
```

设备端（Cydia）：OpenSSH

---

## 1. 构建

```bash
./build_ios6.sh
```

产物在 `build/RelicClaw.app`。

---

## 2. 连接设备

通过 USB 建立 SSH 隧道：

```bash
iproxy 2222 22 &
```

> 如果提示 `Address already in use` 说明已经在跑了，不用管。

SSH 参数（iOS 6 设备需要旧算法）：

```bash
SSH_OPTS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o KexAlgorithms=+diffie-hellman-group1-sha1 -o HostKeyAlgorithms=+ssh-rsa -o Ciphers=+aes128-cbc -o MACs=+hmac-sha1"
```

测试连接：

```bash
sshpass -p alpine ssh $SSH_OPTS -p 2222 root@127.0.0.1 "echo ok"
```

---

## 3. 常规部署（更新代码后）

**不需要重启 SpringBoard**，只需替换文件并杀掉 app 进程：

```bash
# 打包
tar -czf /tmp/RelicClaw.app.tar.gz -C build RelicClaw.app

# 上传
sshpass -p alpine scp $SSH_OPTS -P 2222 \
  /tmp/RelicClaw.app.tar.gz root@127.0.0.1:/tmp/

# 替换 + 重启 app
sshpass -p alpine ssh $SSH_OPTS -p 2222 root@127.0.0.1 \
  "rm -rf /Applications/RelicClaw.app && \
   cd /Applications && tar -xzf /tmp/RelicClaw.app.tar.gz && \
   chmod 755 /Applications/RelicClaw.app/RelicClaw && \
   rm /tmp/RelicClaw.app.tar.gz && \
   killall RelicClaw 2>/dev/null; echo ok"
```

然后重新打开 app 即可。

---

## 4. 首次安装（或改了 app 名称/bundle ID）

首次安装需要刷新图标缓存并重启 SpringBoard：

```bash
sshpass -p alpine ssh $SSH_OPTS -p 2222 root@127.0.0.1 \
  "rm -f /var/mobile/Library/Caches/com.apple.LaunchServices-*.csstore && \
   su mobile -c /usr/bin/uicache && \
   killall SpringBoard"
```

等 SpringBoard 重启后在主屏幕找到 RelicClaw 图标。

---

## 5. 一键构建 + 部署

常规更新（最常用）：

```bash
./build_ios6.sh && \
tar -czf /tmp/RelicClaw.app.tar.gz -C build RelicClaw.app && \
sshpass -p alpine scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  -o KexAlgorithms=+diffie-hellman-group1-sha1 -o HostKeyAlgorithms=+ssh-rsa \
  -o Ciphers=+aes128-cbc -o MACs=+hmac-sha1 \
  -P 2222 /tmp/RelicClaw.app.tar.gz root@127.0.0.1:/tmp/ && \
sshpass -p alpine ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  -o KexAlgorithms=+diffie-hellman-group1-sha1 -o HostKeyAlgorithms=+ssh-rsa \
  -o Ciphers=+aes128-cbc -o MACs=+hmac-sha1 \
  -p 2222 root@127.0.0.1 \
  "rm -rf /Applications/RelicClaw.app && cd /Applications && \
   tar -xzf /tmp/RelicClaw.app.tar.gz && \
   chmod 755 /Applications/RelicClaw.app/RelicClaw && \
   rm /tmp/RelicClaw.app.tar.gz && \
   killall RelicClaw 2>/dev/null; echo ok"
```

---

## 6. OpenClaw AI 配置

RelicClaw 通过局域网连接 Mac 上的 OpenClaw gateway 来获取 AI 能力。

### Mac 端

确保 `~/.openclaw/openclaw.json` 包含：

```json
{
  "gateway": {
    "bind": "lan",
    "http": {
      "endpoints": {
        "chatCompletions": { "enabled": true }
      }
    }
  }
}
```

修改后重启：`openclaw daemon restart`

### App 端

首次打开 app 后，点右上角"设置"确认服务器地址为 `http://<Mac的局域网IP>:18789`。

---

## 7. 调试

### 查看崩溃日志

```bash
sshpass -p alpine ssh $SSH_OPTS -p 2222 root@127.0.0.1 \
  "ls -lt /var/mobile/Library/Logs/CrashReporter/ | head -5"
```

### 检查二进制信息

```bash
file build/RelicClaw.app/RelicClaw                          # 确认 arm_v7
otool -l build/RelicClaw.app/RelicClaw | grep -A3 VERSION   # 确认 iOS 6.0
```

---

## 常见问题

| 问题 | 原因 | 解决 |
|------|------|------|
| `Address already in use` | iproxy 已在运行 | 忽略，或 `killall iproxy` 后重启 |
| `Connection reset by peer` | SSH 算法不兼容 | 确认加了 KexAlgorithms 等兼容参数 |
| `Permission denied` | 密码错误 | 默认密码 `alpine` |
| 图标不出现 | icon cache 未刷新 | 按"首次安装"流程操作 |
| `scp: local ... is not a regular file` | scp 不支持直传 .app 目录 | 用 tar 打包后上传解压 |
| App 闪退 | UIViewController 子类元数据兼容性 | 见 `.cursor/rules/ios6-uiviewcontroller-crash.mdc` |
| AI 无回复 | OpenClaw 未启用 HTTP 端点或 bind 不对 | 检查 openclaw.json 配置，`openclaw daemon restart` |
