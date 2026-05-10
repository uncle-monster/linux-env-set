#!/bin/bash
set -e

# ============================================================
# Linux 环境一键部署脚本
# - clash-for-linux-install 代理部署
# - Claude Code 安装与配置
# - 多模型 API 接入配置
# ============================================================

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

print_info()  { echo -e "${BLUE}[INFO]${NC} $1"; }
print_ok()    { echo -e "${GREEN}[OK]${NC} $1"; }
print_warn()  { echo -e "${YELLOW}[WARN]${NC} $1"; }
print_error() { echo -e "${RED}[ERROR]${NC} $1"; }
print_step()  { echo -e "\n${CYAN}=== $1 ===${NC}"; }

# -------------------- 工具函数 --------------------
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

read_input() {
    local prompt="$1"
    local var_name="$2"
    local default_val="${3:-}"
    local is_secret="${4:-false}"

    if [ "$is_secret" = "true" ]; then
        read -rsp "$prompt" value
        echo
    else
        read -rp "$prompt" value
    fi

    if [ -z "$value" ] && [ -n "$default_val" ]; then
        value="$default_val"
    fi

    printf -v "$var_name" '%s' "$value"
}

confirm() {
    local prompt="$1"
    local response
    read -rp "$prompt [Y/n]: " response
    case "$response" in
        [Nn]*) return 1 ;;
        *) return 0 ;;
    esac
}

# ============================================================
# 第一部分：Clash for Linux 安装
# ============================================================
install_clash() {
    print_step "Clash for Linux 安装"

    if command_exists clashctl; then
        print_warn "clashctl 已存在，跳过安装"
        if confirm "是否重新安装/更新 Clash?"; then
            :
        else
            return 0
        fi
    fi

    if ! command_exists git; then
        print_error "未找到 git，请先安装 git"
        exit 1
    fi

    local install_dir="/tmp/clash-for-linux-install"
    rm -rf "$install_dir"

    print_info "正在下载 clash-for-linux-install..."
    git clone --branch master --depth 1 https://gh-proxy.org/https://github.com/nelvko/clash-for-linux-install.git "$install_dir"

    cd "$install_dir"
    print_info "运行安装脚本，请按提示输入订阅链接..."
    bash install.sh

    # 查找安装路径并创建软链接
    local clashctl_path=""
    if [ -f "/root/clashctl/clashctl" ]; then
        clashctl_path="/root/clashctl/clashctl"
    elif [ -f "$HOME/clashctl/clashctl" ]; then
        clashctl_path="$HOME/clashctl/clashctl"
    else
        clashctl_path=$(find /root "$HOME" -name "clashctl" -type f 2>/dev/null | head -n1)
    fi

    if [ -n "$clashctl_path" ]; then
        ln -sf "$clashctl_path" /usr/local/bin/clashctl 2>/dev/null || {
            print_warn "需要 sudo 权限创建系统软链接"
            sudo ln -sf "$clashctl_path" /usr/local/bin/clashctl
        }
        print_ok "clashctl 已添加到系统路径: /usr/local/bin/clashctl"
    else
        print_warn "未找到 clashctl 路径，请手动添加软链接"
    fi

    # 开启代理
    if command_exists clashctl; then
        print_info "开启系统代理..."
        clashctl on || true
        print_ok "代理已开启"
    fi

    print_info "如需管理订阅，使用: clashctl sub"
    print_info "如需切换节点，使用: clashctl ui"
}

# ============================================================
# 第二部分：Claude Code 安装
# ============================================================
install_claude_code() {
    print_step "Claude Code 安装"

    if command_exists claude; then
        print_warn "Claude Code 已存在"
        claude --version 2>/dev/null || true
        if confirm "是否重新安装?"; then
            :
        else
            return 0
        fi
    fi

    print_info "正在安装 Claude Code..."
    curl -fsSL https://claude.ai/install.sh | bash

    # 添加 PATH
    if ! grep -q '$HOME/.local/bin' "$HOME/.bashrc" 2>/dev/null; then
        echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.bashrc"
        print_ok "已添加 ~/.local/bin 到 PATH"
    fi

    export PATH="$HOME/.local/bin:$PATH"

    # 跳过登录
    local claude_json="$HOME/.claude.json"
    if [ ! -f "$claude_json" ] || ! grep -q '"hasCompletedOnboarding"' "$claude_json" 2>/dev/null; then
        mkdir -p "$HOME/.claude"
        if [ -f "$claude_json" ]; then
            # 如果文件存在但缺少该字段，需要安全地合并
            print_info "配置 ~/.claude.json 跳过登录引导..."
            # 简单处理：如果文件为空或只有 {}，直接覆盖
            local content
            content=$(cat "$claude_json" 2>/dev/null || echo "{}")
            if [ "$content" = "{}" ] || [ -z "$content" ]; then
                echo '{"hasCompletedOnboarding": true}' > "$claude_json"
            else
                # 使用 jq 如果可用，否则提示手动编辑
                if command_exists jq; then
                    echo "$content" | jq '. + {"hasCompletedOnboarding": true}' > "$claude_json.tmp" && mv "$claude_json.tmp" "$claude_json"
                else
                    print_warn "~/.claude.json 已存在，请手动添加: \"hasCompletedOnboarding\": true"
                fi
            fi
        else
            echo '{"hasCompletedOnboarding": true}' > "$claude_json"
        fi
        print_ok "已配置跳过登录引导"
    fi

    print_ok "Claude Code 安装完成"
}

# ============================================================
# 第三部分：模型 API 配置
# ============================================================

# 预置提供商配置模板
# 格式: 名称|BASE_URL|默认模型|说明
declare -a PROVIDERS=(
    "DeepSeek (官方Anthropic兼容)|https://api.deepseek.com/anthropic|deepseek-v4-pro|DeepSeek官方接口，原生支持Anthropic协议"
    "OpenRouter (多模型聚合)|https://openrouter.ai/api|anthropic/claude-sonnet-4|支持300+模型，包括Claude/Gemini/DeepSeek等"
    "Kimi (Moonshot)|https://api.moonshot.cn/anthropic/|kimi-k2|月之暗面Kimi模型"
    "GLM (智谱AI)|https://open.bigmodel.cn/api/anthropic|glm-4-plus|智谱GLM系列模型"
    "SiliconFlow (硅基流动)|https://api.siliconflow.cn/anthropic|deepseek-ai/DeepSeek-V4|国内高性价比API平台"
    "自定义/其他|__CUSTOM__||手动输入Base URL和模型名称"
)

configure_model_api() {
    print_step "模型 API 配置"

    print_info "请选择要接入的模型提供商:"
    echo ""
    local i=1
    local max=${#PROVIDERS[@]}
    for p in "${PROVIDERS[@]}"; do
        local name=$(echo "$p" | cut -d'|' -f1)
        local desc=$(echo "$p" | cut -d'|' -f4)
        printf "  ${CYAN}%d)${NC} %-35s %s\n" "$i" "$name" "($desc)"
        ((i++))
    done
    echo ""

    local choice
    while true; do
        read_input "请输入选项编号 [1-$max]: " choice
        if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -le "$max" ]; then
            break
        fi
        print_error "无效选项，请重新输入"
    done

    local selected="${PROVIDERS[$((choice-1))]}"
    local provider_name=$(echo "$selected" | cut -d'|' -f1)
    local base_url=$(echo "$selected" | cut -d'|' -f2)
    local default_model=$(echo "$selected" | cut -d'|' -f3)

    print_info "已选择: $provider_name"

    # 自定义模式
    if [ "$base_url" = "__CUSTOM__" ]; then
        read_input "请输入 API Base URL (不要带 /v1): " base_url
        if [ -z "$base_url" ]; then
            print_error "Base URL 不能为空"
            return 1
        fi
        read_input "请输入默认模型名称: " default_model
        if [ -z "$default_model" ]; then
            print_error "模型名称不能为空"
            return 1
        fi
    fi

    # 询问API Key
    echo ""
    print_info "请输入 API Key (输入时不会显示):"
    local api_key
    read_input "> " api_key "" true

    if [ -z "$api_key" ]; then
        print_warn "未输入 API Key，将跳过 API 配置"
        return 0
    fi

    # 询问模型映射（可选）
    echo ""
    print_info "当前默认模型: ${default_model:-未设置}"
    if confirm "是否为 Claude Code 的三个模型槽位(Opus/Sonnet/Haiku)分别配置模型?"; then
        local opus_model sonnet_model haiku_model subagent_model

        read_input "Opus 模型 (高能力/长思考) [${default_model}]: " opus_model "$default_model"
        read_input "Sonnet 模型 (均衡) [${default_model}]: " sonnet_model "$default_model"
        read_input "Haiku 模型 (快速/轻量) [${default_model}]: " haiku_model "$default_model"
        read_input "Subagent 模型 (子代理) [${default_model}]: " subagent_model "$default_model"
    else
        local opus_model="$default_model"
        local sonnet_model="$default_model"
        local haiku_model="$default_model"
        local subagent_model="$default_model"
    fi

    # 高级选项
    echo ""
    local disable_betas="1"
    if confirm "是否禁用实验性Beta功能?(推荐，第三方API通常不支持)"; then
        disable_betas="1"
    else
        disable_betas="0"
    fi

    # 生成 settings.json
    local settings_dir="$HOME/.claude"
    local settings_file="$settings_dir/settings.json"
    mkdir -p "$settings_dir"

    # 构建 JSON
    local json_content="{
  \"env\": {"

    json_content+="
    \"ANTHROPIC_BASE_URL\": \"$base_url\","
    json_content+="
    \"ANTHROPIC_AUTH_TOKEN\": \"$api_key\","

    if [ -n "$default_model" ]; then
        json_content+="
    \"ANTHROPIC_MODEL\": \"$default_model\","
    fi
    if [ -n "$opus_model" ]; then
        json_content+="
    \"ANTHROPIC_DEFAULT_OPUS_MODEL\": \"$opus_model\","
    fi
    if [ -n "$sonnet_model" ]; then
        json_content+="
    \"ANTHROPIC_DEFAULT_SONNET_MODEL\": \"$sonnet_model\","
    fi
    if [ -n "$haiku_model" ]; then
        json_content+="
    \"ANTHROPIC_DEFAULT_HAIKU_MODEL\": \"$haiku_model\","
    fi
    if [ -n "$subagent_model" ]; then
        json_content+="
    \"CLAUDE_CODE_SUBAGENT_MODEL\": \"$subagent_model\","
    fi

    json_content+="
    \"CLAUDE_CODE_EFFORT_LEVEL\": \"max\","
    json_content+="
    \"API_TIMEOUT_MS\": \"3000000\","

    if [ "$disable_betas" = "1" ]; then
        json_content+="
    \"CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS\": \"1\""
    else
        # 移除末尾逗号
        json_content=${json_content%,}
    fi

    json_content+="
  }"

    if [ -n "$default_model" ]; then
        json_content+=",
  \"model\": \"$default_model\""
    fi

    json_content+="
}"

    echo "$json_content" > "$settings_file"
    chmod 600 "$settings_file"

    print_ok "配置已保存到: $settings_file"
    print_info "配置文件内容预览:"
    echo "---"
    cat "$settings_file"
    echo "---"

    # 同时输出环境变量方式供参考
    echo ""
    print_info "您也可以在每次会话中使用环境变量方式:"
    cat <<EOF

export ANTHROPIC_BASE_URL="$base_url"
export ANTHROPIC_AUTH_TOKEN="$api_key"
export ANTHROPIC_MODEL="$default_model"
export ANTHROPIC_DEFAULT_OPUS_MODEL="$opus_model"
export ANTHROPIC_DEFAULT_SONNET_MODEL="$sonnet_model"
export ANTHROPIC_DEFAULT_HAIKU_MODEL="$haiku_model"
export CLAUDE_CODE_SUBAGENT_MODEL="$subagent_model"
export CLAUDE_CODE_EFFORT_LEVEL="max"
export API_TIMEOUT_MS="3000000"
EOF
    if [ "$disable_betas" = "1" ]; then
        echo "export CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS=1"
    fi
}

# ============================================================
# 主流程
# ============================================================
main() {
    echo -e "${GREEN}"
    cat <<'BANNER'
╔══════════════════════════════════════════════════════════════╗
║          Linux 环境一键部署脚本                               ║
║     (Clash代理 + Claude Code + 模型API配置)                  ║
╚══════════════════════════════════════════════════════════════╝
BANNER
    echo -e "${NC}"

    # 检查root权限（clash安装通常需要）
    if [ "$EUID" -ne 0 ]; then
        print_warn "当前未以 root 运行，Clash 安装可能需要 sudo"
    fi

    # 菜单
    echo "请选择要执行的操作:"
    echo "  1) 全部安装并配置"
    echo "  2) 仅安装 Clash 代理"
    echo "  3) 仅安装 Claude Code"
    echo "  4) 仅配置模型 API"
    echo "  5) 退出"
    echo ""

    local main_choice
    read_input "请输入选项 [1-5]: " main_choice

    case "$main_choice" in
        1)
            install_clash
            install_claude_code
            configure_model_api
            ;;
        2)
            install_clash
            ;;
        3)
            install_claude_code
            ;;
        4)
            configure_model_api
            ;;
        5)
            print_info "退出脚本"
            exit 0
            ;;
        *)
            print_error "无效选项"
            exit 1
            ;;
    esac

    echo ""
    print_step "部署完成"
    echo ""
    print_info "常用命令:"
    echo "  clashctl on|off|status     - 开启/关闭/查看代理"
    echo "  clashctl ui                - 打开Web面板切换节点"
    echo "  clashctl sub               - 订阅管理"
    echo "  claude                     - 启动 Claude Code"
    echo "  claude /model              - 查看当前模型"
    echo "  claude /status             - 查看连接状态"
    echo ""
    print_info "配置文件位置:"
    echo "  ~/.claude/settings.json    - Claude Code 全局配置(API等)"
    echo "  ~/.claude.json             - Claude Code 用户状态"
    echo ""
    print_warn "请重新打开终端或执行 'source ~/.bashrc' 使环境变量生效"
    echo ""
    print_ok "全部完成!"
}

# 执行主流程
main "$@"
