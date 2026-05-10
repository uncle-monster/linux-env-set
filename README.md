# Linux 环境一键部署

一键部署 Linux 服务器基础环境：**Clash 代理** + **Claude Code** + **多模型 API 配置**。

## 功能

- **Clash 代理**：自动安装 [clash-for-linux-install](https://github.com/nelvko/clash-for-linux-install)，支持订阅链接输入、系统代理开启、Web 面板管理
- **Claude Code**：自动安装并配置，跳过登录引导
- **模型 API 配置**：内置主流第三方 API 提供商模板，交互式配置 `~/.claude/settings.json`

## 支持的模型提供商

| 提供商 | 接入方式 | 特点 |
|--------|----------|------|
| [DeepSeek](https://api-docs.deepseek.com/guides/coding_agents) | 官方 Anthropic 兼容接口 | 原生支持 Claude Code，高性价比 |
| [OpenRouter](https://openrouter.ai) | 聚合 API | 支持 300+ 模型，包括 Claude/Gemini/DeepSeek 等 |
| [Kimi (Moonshot)](https://platform.moonshot.cn) | Anthropic 协议 | 月之暗面长文本模型 |
| [GLM (智谱)](https://open.bigmodel.cn) | Anthropic 协议 | 智谱 GLM 系列 |
| [SiliconFlow](https://siliconflow.cn) | Anthropic 协议 | 国内高性价比平台 |
| 自定义 | 手动输入 | 任意兼容 Anthropic API 的端点 |

## 快速开始

```bash
# 1. 下载脚本
curl -fsSL -o deploy.sh https://raw.githubusercontent.com/uncle-monster/linux-env-set/main/deploy.sh
# 或手动下载到服务器

# 2. 添加执行权限
chmod +x deploy.sh

# 3. 运行
./deploy.sh
```

## 使用指南

运行脚本后选择操作：

```
1) 全部安装并配置
2) 仅安装 Clash 代理
3) 仅安装 Claude Code
4) 仅配置模型 API
5) 退出
```

### Clash 代理管理

```bash
clashctl on              # 开启代理
clashctl off             # 关闭代理
clashctl status          # 查看内核状态
clashctl ui              # 打开 Web 面板（浏览器访问）
clashctl sub             # 订阅管理
clashtun on              # 开启 Tun 模式
```

### Claude Code 使用

```bash
claude                   # 启动 Claude Code
claude /model            # 查看当前模型
claude /status           # 查看连接状态
```

### 模型 API 配置说明

脚本会自动生成 `~/.claude/settings.json`，支持：

- **统一模型**：所有操作使用同一个模型
- **分槽位映射**：为 Opus/Sonnet/Haiku/Subagent 分别指定不同模型（例如 Haiku 使用轻量模型降低成本）
- **Beta 功能控制**：自动禁用实验性 Beta 功能，避免第三方 API 400 错误

配置示例（DeepSeek）：

```json
{
  "env": {
    "ANTHROPIC_BASE_URL": "https://api.deepseek.com/anthropic",
    "ANTHROPIC_AUTH_TOKEN": "sk-xxx",
    "ANTHROPIC_MODEL": "deepseek-v4-pro",
    "ANTHROPIC_DEFAULT_OPUS_MODEL": "deepseek-v4-pro",
    "ANTHROPIC_DEFAULT_SONNET_MODEL": "deepseek-v4-pro",
    "ANTHROPIC_DEFAULT_HAIKU_MODEL": "deepseek-v4-flash",
    "CLAUDE_CODE_SUBAGENT_MODEL": "deepseek-v4-flash",
    "CLAUDE_CODE_EFFORT_LEVEL": "max",
    "API_TIMEOUT_MS": "3000000",
    "CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS": "1"
  },
  "model": "deepseek-v4-pro"
}
```

## 环境变量方式（单次会话）

如果不想写入配置文件，也可以每次手动导出：

```bash
export ANTHROPIC_BASE_URL="https://api.deepseek.com/anthropic"
export ANTHROPIC_AUTH_TOKEN="<your-api-key>"
export ANTHROPIC_MODEL="deepseek-v4-pro"
export ANTHROPIC_DEFAULT_OPUS_MODEL="deepseek-v4-pro"
export ANTHROPIC_DEFAULT_SONNET_MODEL="deepseek-v4-pro"
export ANTHROPIC_DEFAULT_HAIKU_MODEL="deepseek-v4-flash"
export CLAUDE_CODE_SUBAGENT_MODEL="deepseek-v4-flash"
export CLAUDE_CODE_EFFORT_LEVEL="max"
```

## 文件说明

| 文件 | 说明 |
|------|------|
| `deploy.sh` | 主部署脚本 |
| `服务器基础环境配置(代理+Claude Code).md` | 原始配置参考文档 |
| `README.md` | 本文件 |

## 注意事项

- Clash 安装通常需要 `root` 权限，建议以 root 运行脚本或使用 `sudo`
- Claude Code 的第三方 API 配置不要带 `/v1` 后缀，程序会自动追加
- 配置文件 `~/.claude/settings.json` 权限设为 `600`，避免 API Key 泄露
- 切换 API 提供商前建议执行 `claude /logout` 清除缓存的凭证

## 参考

- [clash-for-linux-install](https://github.com/nelvko/clash-for-linux-install)
- [Claude Code 官方文档](https://docs.anthropic.com/en/docs/claude-code/overview)
- [DeepSeek API 文档](https://api-docs.deepseek.com/guides/coding_agents)
