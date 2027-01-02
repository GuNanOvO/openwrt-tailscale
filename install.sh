#!/bin/sh

# 脚本信息
SCRIPT_VERSION="v1.2.0"
SCRIPT_DATE="2026/12/29"

# 基本配置
REPO="gunanovo/openwrt-tailscale"
REPO_TINY="${REPO}-tiny"
REPO_FULL="${REPO}-full"
ACTIVE_REPO="${REPO}"
TAILSCALE_VARIANT="standard"
TAILSCALE_LOCAL_VARIANT=""
VARIANT_EXPLICIT="false"
TAILSCALE_VARIANT_MARKER="/usr/sbin/.tailscale_variant"
CUSTOM_PROXY_BASE=""
REPO_URL="https://github.com/${REPO}"
URL_HEAD="https://raw.githubusercontent.com/${ACTIVE_REPO}/refs/heads/feed"
TAILSCALE_FILE="" # 由get_tailscale_info设置
PACKAGES_TO_CHECK="libc kmod-tun ca-bundle"

# 代理头
PROXYS="https://ghfast.top/${URL_HEAD}
https://gh-proxy.org/${URL_HEAD}
https://cdn.jsdelivr.net/gh/${REPO}@feed
https://raw.githubusercontent.com/${REPO}/refs/heads/feed"

# 使用自定义代理头
USE_CUSTOM_PROXY="false"

# 可用URL_HEAD, 由test_proxy设置
AVAILABLE_URL_HEAD=""

# TMP安装 [/usr/sbin/tailscale]
TMP_TAILSCALE='#!/bin/sh
                set -e

                if [ -f "/tmp/tailscale" ]; then
                    /tmp/tailscale "$@"
                fi'

TAILSCALE_LATEST_VERSION="" # 由get_tailscale_info设置
TAILSCALE_LOCAL_VERSION=""
IS_TAILSCALE_INSTALLED="false"
TAILSCALE_INSTALL_STATUS="none"
FOUND_TAILSCALE_FILE="false"

PACKAGE_MANAGER=""
DEVICE_TARGET=""
DEVICE_MEM_TOTAL=""
DEVICE_MEM_FREE=""
DEVICE_STORAGE_TOTAL=""
DEVICE_STORAGE_AVAILABLE=""
TAILSCALE_FILE_SIZE="" # 由get_tailscale_info设置

TAILSCALE_PERSISTENT_INSTALLABLE=""
TAILSCALE_TEMP_INSTALLABLE=""
TAILSCALE_BINARY_INSTALLABLE=""

# 二进制安装路径 [默认: /usr/sbin]
BINARY_INSTALL_PATH="/usr/sbin"
# 自定义安装路径 (由 --install-path 设置)
CUSTOM_INSTALL_PATH=""
# 安装模式标记文件
TAILSCALE_MODE_MARKER="/usr/sbin/.tailscale_install_mode"

# 免交互模式（跳过确认提示）
YES_MODE="false"

# Cron 自动更新
CRON_SCRIPT="/usr/sbin/tailscale-update-check"
CRON_ID="# tailscale-auto-update"
CRON_LOG="/var/log/tailscale-update.log"

ENABLE_INIT_PROGRESS_BAR="true"


# 函数：脚本信息
script_info() {
    echo "#╔╦╗┌─┐ ┬ ┬  ┌─┐┌─┐┌─┐┬  ┌─┐  ┌─┐┌┐┌  ╔═╗┌─┐┌─┐┌┐┌ ╦ ╦ ┬─┐┌┬┐  ╦ ┌┐┌┌─┐┌┬┐┌─┐┬  ┬  ┌─┐┬─┐#"
    echo "# ║ ├─┤ │ │  └─┐│  ├─┤│  ├┤   │ ││││  ║ ║├─┘├┤ │││ ║║║ ├┬┘ │   ║ │││└─┐ │ ├─┤│  │  ├┤ ├┬┘#"
    echo "# ╩ ┴ ┴ ┴ ┴─┘└─┘└─┘┴ ┴┴─┘└─┘  └─┘┘└┘  ╚═╝┴  └─┘┘└┘ ╚╩╝ ┴└─ ┴   ╩ ┘└┘└─┘ ┴ ┴ ┴┴─┘┴─┘└─┘┴└─#"
    echo "┌────────────────────────────────────────────────────────────────────────────────────────┐"
    echo "│ 一个用于在OpenWrt上安装Tailscale或更新Tailscale或...的一个脚本。                       │"
    echo "│ 项目地址: "$REPO_URL"                                │"
    echo "│ 脚本版本: "$SCRIPT_VERSION"                                                                       │"
    echo "│ 更新日期: "$SCRIPT_DATE"                                                                   │"
    echo "│ 感谢您的使用, 如有帮助, 还请点颗star /<3                                               │"
    echo "└────────────────────────────────────────────────────────────────────────────────────────┘"
}

# 函数：设置DNS
set_system_dns() {
    cat <<EOF > /etc/resolv.conf
search lan
nameserver 223.5.5.5
nameserver 119.29.29.29
EOF
}

# 函数：切换构建版本（standard / tiny / full）
set_variant() {
    local variant="$1"
    case "$variant" in
        standard)
            TAILSCALE_VARIANT="standard"
            ACTIVE_REPO="$REPO"
            ;;
        tiny)
            TAILSCALE_VARIANT="tiny"
            ACTIVE_REPO="$REPO_TINY"
            ;;
        full)
            TAILSCALE_VARIANT="full"
            ACTIVE_REPO="$REPO_FULL"
            ;;
        *)
            echo "[ERROR]: 无效的构建版本 '$variant'，请使用: standard、tiny 或 full" >&2
            return 1
            ;;
    esac

    URL_HEAD="https://raw.githubusercontent.com/${ACTIVE_REPO}/refs/heads/feed"
    if [ "$USE_CUSTOM_PROXY" = "true" ] && [ -n "$CUSTOM_PROXY_BASE" ]; then
        PROXYS="${CUSTOM_PROXY_BASE}/${URL_HEAD}"
    else
        PROXYS="https://ghfast.top/${URL_HEAD}
https://gh-proxy.org/${URL_HEAD}
https://cdn.jsdelivr.net/gh/${ACTIVE_REPO}@feed
https://raw.githubusercontent.com/${ACTIVE_REPO}/refs/heads/feed"
    fi
    AVAILABLE_URL_HEAD=""
    return 0
}

# 函数：去除用户输入中的空白字符（兼容禁用 POSIX 字符类的 OpenWrt BusyBox tr）
trim_input() {
    printf '%s' "$1" | tr -d ' \r\n\t'
}

# 函数：未显式指定 --variant 时自动沿用本机已安装版本
auto_select_installed_variant() {
    if [ "$VARIANT_EXPLICIT" != "true" ] && [ -n "$TAILSCALE_LOCAL_VARIANT" ]; then
        set_variant "$TAILSCALE_LOCAL_VARIANT"
    fi
}

# 函数：若已配置定时更新副本，同步更新 /usr/sbin/tailscale-install.sh
sync_cron_script_copy() {
    if [ -f "/usr/sbin/tailscale-install.sh" ] && [ -f "$0" ] && [ ! -L "$0" ]; then
        if [ "$0" != "/usr/sbin/tailscale-install.sh" ]; then
            local src_uid=""
            src_uid="$(ls -ldn "$0" 2>/dev/null | awk '{print $3}')"
            if [ "$src_uid" = "0" ]; then
                local tmp_copy="/usr/sbin/.tailscale-install.sh.tmp.$$"
                if cp "$0" "$tmp_copy" 2>/dev/null \
                    && chmod 755 "$tmp_copy" 2>/dev/null \
                    && mv -f "$tmp_copy" /usr/sbin/tailscale-install.sh 2>/dev/null; then
                    :
                else
                    rm -f "$tmp_copy" 2>/dev/null || true
                fi
            fi
        fi
    fi
}

check_package_manager() {
    if command -v opkg >/dev/null 2>&1; then
        PACKAGE_MANAGER="opkg"
    elif command -v apk >/dev/null 2>&1; then
        PACKAGE_MANAGER="apk"
    else
        PACKAGE_MANAGER=""
        echo "[WARNING]: 未找到包管理器(opkg/apk)"
        echo "[WARNING]: 无法识别设备架构, 持久/临时/二进制安装均不可用"
        echo "[WARNING]: 请先安装 opkg 或 apk 后重试"
    fi
}

# 函数：清理包管理器生成的配置/init 备份文件（tailscale-opkg、*.apk-new 等）
cleanup_package_backups() {
    rm -f /etc/config/tailscale-opkg /etc/config/tailscale.apk-new /etc/config/tailscale.opkg-new \
        /etc/init.d/tailscale.apk-new /etc/init.d/tailscale.opkg-new 2>/dev/null || true
}

# 函数：移除包管理器中的 tailscale 记录（模式转换时调用）
# 只删旧文件不删记录会导致同版本重装被跳过、文件缺失; 配置先备份后恢复
pkg_remove_tailscale() {
    local cfg_backup=""
    if [ -f "/etc/config/tailscale" ]; then
        cfg_backup="/tmp/tailscale.conf.convert-backup"
        cp "/etc/config/tailscale" "$cfg_backup" 2>/dev/null || cfg_backup=""
    fi
    if [ "$PACKAGE_MANAGER" = "apk" ]; then
        apk del tailscale >/dev/null 2>&1 || true
    elif [ "$PACKAGE_MANAGER" = "opkg" ]; then
        opkg remove tailscale >/dev/null 2>&1 || true
    fi
    if [ -n "$cfg_backup" ] && [ -f "$cfg_backup" ] && [ ! -f "/etc/config/tailscale" ]; then
        mv "$cfg_backup" "/etc/config/tailscale" 2>/dev/null || true
    fi
    rm -f "/tmp/tailscale.conf.convert-backup" 2>/dev/null || true
    cleanup_package_backups
}

# 函数：获取设备架构
check_device_target() {
    local exclude_target='powerpc_64_e5500|powerpc_464fp|powerpc_8548|armeb_xscale'
    local raw_target

    if [ "$PACKAGE_MANAGER" = "opkg" ]; then
        raw_target="$(opkg print-architecture 2>/dev/null \
            | awk '{print $2}' \
            | grep -vE '^(all|noarch)$' \
            | head -n 1)"
    elif [ "$PACKAGE_MANAGER" = "apk" ]; then
        raw_target="$(cat /etc/apk/arch 2>/dev/null)"
    fi

    if [ -z "$raw_target" ]; then
        echo "[ERROR]: 无法获取设备架构（需要 opkg/apk 查询），脚本退出。"
        exit 1
    fi

    raw_target="$(printf '%s' "$raw_target" \
        | tr -d '\r\n\t\\ ' )"

    if printf '%s' "$raw_target" | grep -qiE "$exclude_target"; then
        echo "[ERROR]: 当前架构 [$raw_target] 不受支持，脚本退出。"
        exit 1
    fi

    DEVICE_TARGET="$raw_target"
}

# 函数：检测tailscale安装状态
check_tailscale_install_status() {
    local bin_bin="/usr/bin/tailscaled"
    local bin_sbin="/usr/sbin/tailscaled"
    local bin_tmp="/tmp/tailscaled"

    TAILSCALE_LOCAL_VARIANT=""
    local has_bin=false
    local has_sbin=false
    local has_tmp=false
    local bin_is_script=false
    local bin_is_symlink=false

    [ -f "$bin_bin" ] && has_bin=true
    [ -f "$bin_sbin" ] && has_sbin=true
    [ -f "$bin_tmp" ] && has_tmp=true
    [ -L "$bin_sbin" ] && bin_is_symlink=true
    [ -L "$bin_bin" ] && bin_is_symlink=true

    if $has_bin && ! $bin_is_symlink; then
        if head -n 1 "$bin_bin" 2>/dev/null | grep -q "^#!"; then
            bin_is_script=true
        fi
    fi

    if $has_sbin && ! $bin_is_symlink; then
        if head -n 1 "$bin_sbin" 2>/dev/null | grep -q "^#!"; then
            bin_is_script=true
        fi
    fi

    if command -v tailscale >/dev/null 2>&1; then
        local raw_ver_out version_output
        raw_ver_out=$(tailscale version 2>/dev/null)
        version_output=$(printf '%s\n' "$raw_ver_out" | grep -oE '[0-9]+\.[0-9]+\.[0-9]+-[0-9]+' | head -n 1 | sed 's/-\([0-9][0-9]*\)$/-r\1/')
        if [ -z "$version_output" ]; then
            version_output=$(printf '%s\n' "$raw_ver_out" | head -n 1 | tr -d ' \r\n\t')
        fi
        [ -n "$version_output" ] && TAILSCALE_LOCAL_VERSION="$version_output"
        case "$raw_ver_out" in
            *"(OpenWrt-Tiny)"*) TAILSCALE_LOCAL_VARIANT="tiny" ;;
            *"(OpenWrt-Full)"*) TAILSCALE_LOCAL_VARIANT="full" ;;
            *"(OpenWrt-UPX)"*)  TAILSCALE_LOCAL_VARIANT="standard" ;;
        esac
    fi

    # 灵活状态判定
    if $has_tmp; then
        if $bin_is_script; then
            # 核心场景：二进制在 tmp，usr 下是引导脚本
            TAILSCALE_INSTALL_STATUS="temp"
            IS_TAILSCALE_INSTALLED="true"
        elif $has_bin || $has_sbin; then
            # 冲突场景：tmp 有，usr 也有真实的二进制
            TAILSCALE_INSTALL_STATUS="unknown"
            IS_TAILSCALE_INSTALLED="true"
        else
            # 纯临时场景：只有 tmp 有
            TAILSCALE_INSTALL_STATUS="temp"
            IS_TAILSCALE_INSTALLED="true"
        fi
    elif $has_bin || $has_sbin; then
        if $bin_is_symlink; then
            # 符号链接 → 二进制安装模式（二进制在自定义路径）
            TAILSCALE_INSTALL_STATUS="binary"
            IS_TAILSCALE_INSTALLED="true"
        elif $bin_is_script; then
            # 检查是临时安装脚本还是二进制安装脚本
            if grep -q "/tmp/tailscaled" "$bin_sbin" 2>/dev/null || grep -q "/tmp/tailscaled" "$bin_bin" 2>/dev/null; then
                TAILSCALE_INSTALL_STATUS="temp"
                IS_TAILSCALE_INSTALLED="true"
            else
                TAILSCALE_INSTALL_STATUS="binary"
                IS_TAILSCALE_INSTALLED="true"
            fi
        else
            # 持久化场景：usr/sbin 下有真实二进制文件
            TAILSCALE_INSTALL_STATUS="persistent"
            IS_TAILSCALE_INSTALLED="true"
        fi
    else
        IS_TAILSCALE_INSTALLED="false"
    fi

    # 通过标记文件覆盖检测（处理安装路径 = /usr/sbin 的情况）
    if [ -f "$TAILSCALE_MODE_MARKER" ]; then
        local marker_path
        marker_path=$(cat "$TAILSCALE_MODE_MARKER" 2>/dev/null | cut -d':' -f2)
        if [ -n "$marker_path" ] && [ -f "${marker_path}/tailscaled" ]; then
            TAILSCALE_INSTALL_STATUS="binary"
            IS_TAILSCALE_INSTALLED="true"
            if command -v tailscale >/dev/null 2>&1; then
                local raw_ver_out version_output
                raw_ver_out=$(tailscale version 2>/dev/null)
                version_output=$(printf '%s\n' "$raw_ver_out" | grep -oE '[0-9]+\.[0-9]+\.[0-9]+-[0-9]+' | head -n 1 | sed 's/-\([0-9][0-9]*\)$/-r\1/')
                if [ -z "$version_output" ]; then
                    version_output=$(printf '%s\n' "$raw_ver_out" | head -n 1 | tr -d ' \r\n\t')
                fi
                [ -n "$version_output" ] && TAILSCALE_LOCAL_VERSION="$version_output"
                case "$raw_ver_out" in
                    *"(OpenWrt-Tiny)"*) TAILSCALE_LOCAL_VARIANT="tiny" ;;
                    *"(OpenWrt-Full)"*) TAILSCALE_LOCAL_VARIANT="full" ;;
                    *"(OpenWrt-UPX)"*)  TAILSCALE_LOCAL_VARIANT="standard" ;;
                esac
            fi
        fi
    fi

    if [ -z "$TAILSCALE_LOCAL_VARIANT" ] && { [ "$IS_TAILSCALE_INSTALLED" = "true" ] || [ "${DOWNLOAD_ONLY:-false}" = "true" ]; } && [ -f "$TAILSCALE_VARIANT_MARKER" ]; then
        local marker_variant
        marker_variant=$(head -n 1 "$TAILSCALE_VARIANT_MARKER" 2>/dev/null | tr -d ' \r\n\t')
        case "$marker_variant" in
            standard|tiny|full) TAILSCALE_LOCAL_VARIANT="$marker_variant" ;;
        esac
    fi

    [ "$IS_TAILSCALE_INSTALLED" = "true" ] && FOUND_TAILSCALE_FILE="true"
}

# 函数：检查设备运行内存
check_device_memory() {
    local mem_info=$(free 2>/dev/null | grep "Mem:")
    local mem_total_kb=$(echo "$mem_info" | awk '{print $2}')
    local mem_available_kb=$(echo "$mem_info" | awk '{print $7}')

    [ -z "$mem_available_kb" ] && mem_available_kb=$(echo "$mem_info" | awk '{print $4}')

    if [ -z "$mem_total_kb" ] || ! echo "$mem_total_kb" | grep -q '^[0-9]\+$'; then
        echo "[ERROR]: 无法识别设备总内存数值" && exit 1
    fi

    if [ -z "$mem_available_kb" ] || ! echo "$mem_available_kb" | grep -q '^[0-9]\+$'; then
        echo "[ERROR]: 无法识别设备可用内存数值" && exit 1
    fi

    DEVICE_MEM_TOTAL=$((mem_total_kb / 1024))
    DEVICE_MEM_FREE=$((mem_available_kb / 1024))
}

# 函数：检查设备存储空间
check_device_storage() {
    local mount_point="${1:-/}"

    local storage_info=$(df -Pk "$mount_point")
    local storage_used_kb=$(echo "$storage_info" | awk 'NR==2 {print $(NF-3)}')
    local storage_available_kb=$(echo "$storage_info" | awk 'NR==2 {print $(NF-2)}')

    if [ -z "$storage_used_kb" ] || ! echo "$storage_used_kb" | grep -q '^[0-9]\+$'; then
        echo "[ERROR]: 无法识别 $mount_point 的已用空间数值" && exit 1
    fi

    if ! echo "$storage_available_kb" | grep -q '^[0-9]\+$'; then
        echo "[ERROR]: 无法识别 $mount_point 的可用空间数值" && exit 1
    fi

    DEVICE_STORAGE_TOTAL=$(( (storage_used_kb + storage_available_kb) / 1024 ))
    DEVICE_STORAGE_AVAILABLE=$((storage_available_kb / 1024))
}

# 函数：测试proxy
test_proxy() {
    local non_fatal="${1:-false}"
    local attempt_range="1 2 3"
    # 超时时间（秒）
    local attempt_timeout=10
    local version

    # 后台守护模式下沿用前台已选定（含自定义代理）的地址，避免配置丢失
    # 仅当 TS_PROXY_URL 确实指向当前 ACTIVE_REPO 时才复用，避免跨版本串源
    if [ -n "${TS_PROXY_URL:-}" ]; then
        case "$TS_PROXY_URL" in
            *"/${ACTIVE_REPO}/"*|*"/${ACTIVE_REPO}@"*)
                AVAILABLE_URL_HEAD="$TS_PROXY_URL"
                return 0
                ;;
        esac
    fi

    for attempt_times in $attempt_range; do
        for attempt_proxy in $PROXYS; do
            attempt_url="$attempt_proxy/${DEVICE_TARGET}/version"
            version=$(wget -qO- --timeout=$attempt_timeout "$attempt_url" | tr -d ' \n\r')

            if [ -n "$version" ] && [[ "$version" =~ ^[0-9] ]]; then
                AVAILABLE_URL_HEAD="$attempt_proxy"
                break 2
            fi
        done
    done

    if [ "$USE_CUSTOM_PROXY" == "true" ] && [ -z "$AVAILABLE_URL_HEAD" ]; then
        echo ""
        echo "[ERROR]: 您的自定义代理不可用..."
        [ "$non_fatal" = "true" ] && return 1
        exit 1
    fi

    if [ -z "$AVAILABLE_URL_HEAD" ]; then
        echo "[ERROR]: 所有代理均不可用..."
        echo "1. 确保网络连接正常"
        echo "2. 重试"
        echo "3. 报告开发者"
        [ "$non_fatal" = "true" ] && return 1
        exit 1
    fi
}

# 函数：获取tailscale信息
get_tailscale_info() {
    local version
    local file_size
    # 参数调用路径（如 --persistent-install）可能未执行设备信息检查，
    # 这里补齐依赖，避免空值参与算术比较（out of range）
    if [ -z "$DEVICE_MEM_FREE" ]; then
        check_device_memory
    fi
    if [ -z "$DEVICE_STORAGE_AVAILABLE" ]; then
        check_device_storage
    fi
    # 尝试3次
    local attempt_range="1 2 3"
    # 超时时间（秒）
    local attempt_timeout=10

    for attempt_times in $attempt_range; do
        version=$(wget -qO- --timeout=$attempt_timeout "$AVAILABLE_URL_HEAD/${DEVICE_TARGET}/version" | tr -d ' \n\r')
        if [ "$TAILSCALE_VARIANT" = "full" ]; then
            if [ -n "$version" ]; then
                break
            else
                sleep 1
            fi
        else
            file_size=$(wget -qO- --timeout=$attempt_timeout "$AVAILABLE_URL_HEAD/${DEVICE_TARGET}/bin.size" | tr -d ' \n\r')
            if [ -n "$version" ] && [ -n "$file_size" ]; then
                break
            else
                sleep 1
            fi
        fi
    done

    if [ -z "$version" ] || { [ "$TAILSCALE_VARIANT" != "full" ] && [ -z "$file_size" ]; }; then
        echo ""
        echo "[ERROR]: 无法获取 tailscale 版本或文件大小"
        echo "1. 确保网络连接正常"
        echo "2. 重试"
        echo "3. 报告开发者"
        exit 1
    fi

    # 校验版本号与文件大小格式：代理/门户返回的 HTML 等内容参与算术运算
    # 或拼接下载地址会导致脚本异常，这里提前拦截
    case "$version" in
        ''|*[!0-9A-Za-z.-]*)
            echo "[ERROR]: 获取到的版本号无效: $version"
            echo "[ERROR]: 请检查网络或代理设置后重试"
            exit 1
            ;;
    esac
    if [ "$TAILSCALE_VARIANT" != "full" ]; then
        case "$file_size" in
            ''|*[!0-9]*)
                echo "[ERROR]: 获取到的文件大小无效: $file_size"
                echo "[ERROR]: 请检查网络或代理设置后重试"
                exit 1
                ;;
        esac
    fi

    TAILSCALE_LATEST_VERSION="$version"
    # package files are named tailscale-<version>-r<release> (e.g. tailscale-1.102.4-r2);
    # fall back to r1 for older feeds whose version file carries no release suffix
    case "$TAILSCALE_LATEST_VERSION" in
        *-r*) TAILSCALE_FILE="tailscale-${TAILSCALE_LATEST_VERSION}" ;;
        *)    TAILSCALE_FILE="tailscale-${TAILSCALE_LATEST_VERSION}-r1" ;;
    esac

    if [ "$TAILSCALE_VARIANT" = "full" ]; then
        # full 变体仅托管 .ipk/.apk（解压约 27-30MB），不提供裸 tailscaled
        # 持久升级时旧 /usr/sbin/tailscaled 会被替换，计入其已占空间避免误判空间不足
        local existing_bin_mb=0
        if [ "$TAILSCALE_INSTALL_STATUS" = "persistent" ] && [ -f "/usr/sbin/tailscaled" ]; then
            existing_bin_mb=$(( $(wc -c < "/usr/sbin/tailscaled" 2>/dev/null || echo 0) / 1024 / 1024 ))
        fi
        TAILSCALE_FILE_SIZE=30
        if [ $((DEVICE_STORAGE_AVAILABLE + existing_bin_mb)) -gt "$TAILSCALE_FILE_SIZE" ]; then
            TAILSCALE_PERSISTENT_INSTALLABLE="true"
        else
            TAILSCALE_PERSISTENT_INSTALLABLE="false"
        fi
        TAILSCALE_TEMP_INSTALLABLE="false"
        TAILSCALE_BINARY_INSTALLABLE="false"
        return 0
    fi

    TAILSCALE_FILE_SIZE=$((file_size / 1024 / 1024))

    if [ "$DEVICE_STORAGE_AVAILABLE" -gt "$TAILSCALE_FILE_SIZE" ]; then
        TAILSCALE_PERSISTENT_INSTALLABLE="true"
    else
        TAILSCALE_PERSISTENT_INSTALLABLE="false"
    fi

    if [ "$DEVICE_MEM_FREE" -gt "$TAILSCALE_FILE_SIZE" ]; then
        TAILSCALE_TEMP_INSTALLABLE="true"
    else
        TAILSCALE_TEMP_INSTALLABLE="false"
    fi

    # 二进制安装可行性：检查目标路径所在分区的可用空间
    local binary_path_check="${CUSTOM_INSTALL_PATH:-/usr/sbin}"
    local binary_mount_point="/"
    # 尝试获取二进制安装路径的挂载点
    if [ -d "$binary_path_check" ]; then
        binary_mount_point="$binary_path_check"
    fi
    local binary_storage_info=$(df -Pk "$binary_mount_point" 2>/dev/null | awk 'NR==2 {print $(NF-2)}')
    if [ -n "$binary_storage_info" ] && [ "$binary_storage_info" -gt "$((TAILSCALE_FILE_SIZE * 1024))" ] 2>/dev/null; then
        TAILSCALE_BINARY_INSTALLABLE="true"
    else
        TAILSCALE_BINARY_INSTALLABLE="false"
    fi
}

# 函数：更新
update() {
    echo "[INFO]: 正在更新 (目标版本: $TAILSCALE_VARIANT)..."
    if [ "$TAILSCALE_VARIANT" = "full" ] && [ "$TAILSCALE_INSTALL_STATUS" != "persistent" ]; then
        if [ "$TAILSCALE_PERSISTENT_INSTALLABLE" = "true" ]; then
            echo "[INFO]: full 变体仅支持持久安装，将自动切换为持久安装..."
            persistent_install "true" "true" || return $?
        else
            echo "[ERROR]: full 变体仅提供 .ipk/.apk 安装包且当前可用存储不足 (需 > 30M)" >&2
            return 1
        fi
    elif [ "$TAILSCALE_INSTALL_STATUS" = "temp" ]; then
        echo "[INFO]: 检测到临时安装模式，执行临时安装更新..."
        temp_install "" "true" || return $?
    elif [ "$TAILSCALE_INSTALL_STATUS" = "persistent" ]; then
        echo "[INFO]: 检测到持久安装模式，执行持久安装更新..."
        persistent_install "" "true" || return $?
    elif [ "$TAILSCALE_INSTALL_STATUS" = "binary" ]; then
        echo "[INFO]: 检测到二进制安装模式，执行二进制安装更新..."
        binary_install "" "true" || return $?
    fi

    # 如果更新已经重新安装了tailscale, 跳过重启确认
    if [ "$YES_MODE" = "true" ]; then
        # 安装流程已按需重启服务, 此处不再重复 stop/start
        echo "[INFO]: --yes 模式: 安装流程已完成服务重启"
        init "" "false"
        return
    fi

    while true; do
        echo "┌─ [WARNING]!!!请您确认以下信息:"
        echo "│"
        echo "│ 您正在执行更新Tailscale, Tailscale需要重启, 如果您当"
        echo "│ 当前正在通过Tailscale连接至设备有可能断开与设备的连接"
        echo "│ 请您确认您的操作, 避免造成失! 感谢您的使用!"
        echo "└─"
        echo ""

        read -n 1 -p "确认重启tailscale吗? (y/N): " choice

        if [ "$choice" = "Y" ] || [ "$choice" = "y" ]; then
            echo "[INFO]: 停止tailscale服务..."
            /etc/init.d/tailscale stop
            echo "[INFO]: 启动tailscale服务..."
            /etc/init.d/tailscale start
            echo "[INFO]: tailscale服务重启完成"
            break
        else
            echo "[INFO]: 取消重启tailscale，稍后可自行通过命令 /etc/init.d/tailscale stop && /etc/init.d/tailscale start 来重启tailscale服务"
            break
        fi
    done

    init "" "false"
}

# 函数：卸载
remove() {
    if [ "$YES_MODE" != "true" ]; then
        while true; do
            echo "┌─ [WARNING]!!!请您确认以下信息:"
            echo "│"
            echo "│ 您正在执行卸载Tailscale, 卸载后,您所有依托于Tailscale"
            echo "│ 的服务都将失效, 如果您当前正在通过Tailscale连接至设备"
            echo "│ 则有可能断开与设备的连接, 请您确认您的操作, 避免造成"
            echo "│ 损失! 感谢您的使用!"
            echo "└─"
            echo ""

            read -n 1 -p "确认卸载tailscale吗? (y/N): " choice

            if [ "$choice" = "Y" ] || [ "$choice" = "y" ]; then
                break
            else
                echo "[INFO]: 取消卸载"
                return
            fi
        done
    fi

    echo "[INFO]: 开始卸载tailscale..."
    tailscale_stoper

    if [ "$TAILSCALE_INSTALL_STATUS" = "persistent" ]; then
        echo "[INFO]: 移除持久安装的tailscale包..."
        if [ "$PACKAGE_MANAGER" = "opkg" ]; then
            opkg remove tailscale
            echo "[INFO]: opkg包移除完成"
        elif [ "$PACKAGE_MANAGER" = "apk" ]; then
            apk del tailscale
            echo "[INFO]: apk包移除完成"
        fi
    fi

    # 包管理器仍登记 tailscale 说明删除被依赖阻止 (如 luci-app-tailscale-community);
    # 继续删除文件会破坏依赖它的包, 因此中止卸载并恢复服务
    if [ "$PACKAGE_MANAGER" = "apk" ] && apk info 2>/dev/null | grep -q "^tailscale$"; then
        echo "[ERROR]: tailscale 仍被包管理器登记 (可能被其他包依赖), 已中止卸载"
        echo "[ERROR]: 请先卸载依赖 tailscale 的包 (如 luci-app-tailscale-community) 后重试"
        /etc/init.d/tailscale start 2>/dev/null || true
        exit 1
    fi
    if [ "$PACKAGE_MANAGER" = "opkg" ] && opkg list-installed 2>/dev/null | grep -q "^tailscale "; then
        echo "[ERROR]: tailscale 仍被包管理器登记 (可能被其他包依赖), 已中止卸载"
        echo "[ERROR]: 请先卸载依赖 tailscale 的包 (如 luci-app-tailscale-community) 后重试"
        /etc/init.d/tailscale start 2>/dev/null || true
        exit 1
    fi

    # 清理脚本创建的 cron 自动更新任务及辅助脚本（不删除用户下载的 /usr/sbin/install.sh）
    if grep -q "$CRON_ID" /etc/crontabs/root 2>/dev/null \
        || [ -e "$CRON_SCRIPT" ] || [ -e "/usr/sbin/tailscale-install.sh" ]; then
        cron_remove
    fi

    # 如果是二进制安装模式，清理二进制安装路径下的文件
    if [ "$TAILSCALE_INSTALL_STATUS" = "binary" ]; then
        local binary_path=""
        if [ -f "$TAILSCALE_MODE_MARKER" ]; then
            binary_path=$(cat "$TAILSCALE_MODE_MARKER" 2>/dev/null | cut -d':' -f2)
        fi
        if [ -z "$binary_path" ]; then
            binary_path="${CUSTOM_INSTALL_PATH:-/usr/sbin}"
        fi
        echo "[INFO]: 清理二进制安装文件: ${binary_path}"
        rm -f "${binary_path}/tailscale" "${binary_path}/tailscaled" 2>/dev/null || true
        echo "[INFO]: 二进制安装文件清理完成"
    fi

    # remove指定目录的 tailscale 或 tailscaled 文件
    local directories="/etc/init.d /etc /etc/config /usr/bin /usr/sbin /tmp /var/lib"
    local binaries="tailscale tailscaled"

    echo "[INFO]: 清理tailscale相关文件..."
    for dir in $directories; do
        for bin in $binaries; do
            if [ -f "$dir/$bin" ] || [ -L "$dir/$bin" ]; then
                echo "[INFO]: 删除文件: $dir/$bin"
                rm -rf $dir/$bin
                echo "[INFO]: 已删除文件: $dir/$bin"
            fi
        done
    done

    # 清理安装模式与变体标记
    rm -f "$TAILSCALE_MODE_MARKER" "$TAILSCALE_VARIANT_MARKER" 2>/dev/null || true
    cleanup_package_backups

    echo "[INFO]: 删除tailscale虚拟网卡..."
    ip link delete tailscale0
    echo "[INFO]: tailscale卸载完成"
    script_exit
}

# 函数：清理未知文件
remove_unknown_file() {
    while true; do
        echo "┌─ [WARNING]!!!请您确认以下信息:"
        echo "│"
        echo "│ 您正在执行删除Tailscale残留文件,如果这些文件为您自行"
        echo "│ 创建,则不应该被删除,请您取消该操作!"
        echo "│ 请您确认您的操作, 避免造成损失!"
        echo "└─"
        echo ""

        # remove指定目录的 tailscale 或 tailscaled 文件
        local directories="/etc/init.d /etc /etc/config /usr/bin /usr/sbin /tmp /var/lib"
        local files="tailscale tailscaled"

        echo "[INFO]: 扫描tailscale残留文件..."
        for dir in $directories; do
            for file in $files; do
                if [ -f "$dir/$file" ] || [ -L "$dir/$file" ]; then
                    echo "[INFO]: 找到文件: $dir/$file"
                fi
            done
        done

        read -n 1 -p "确认删除残留文件吗? (y/N): " choice

        if [ "$choice" = "Y" ] || [ "$choice" = "y" ]; then
            echo "[INFO]: 开始删除残留文件..."
            tailscale_stoper

            for dir in $directories; do
                for file in $files; do
                    if [ -f "$dir/$file" ] || [ -L "$dir/$file" ]; then
                        echo "[INFO]: 删除文件: $dir/$file"
                        rm -rf $dir/$file
                        echo "[INFO]: 已删除文件: $dir/$file"
                    fi
                done
            done

            echo "[INFO]: 删除tailscale虚拟网卡..."
            ip link delete tailscale0
            rm -f "$TAILSCALE_MODE_MARKER" "$TAILSCALE_VARIANT_MARKER" 2>/dev/null || true

            echo "[INFO]: 已删除所有残留文件，重启脚本..."
            sleep 2
            exec "$0" "$@"

            break
        else
            echo "[INFO]: 取消删除残留文件"
            break
        fi
    done
}

# 函数：清理旧的安装文件
clean_old_installation() {
    if [ "$IS_TAILSCALE_INSTALLED" = "true" ]; then
        echo "[INFO]: 清理旧的安装文件..."
        local old_paths="/usr/bin/tailscale /usr/bin/tailscaled"
        for file in $old_paths; do
            if [ -f "$file" ]; then
                echo "[INFO]: 删除旧文件: $file"
                rm -f "$file"
                echo "[INFO]: 已删除旧文件: $file"
            fi
        done
        echo "[INFO]: 旧文件清理完成"
    else
        echo "[INFO]: 未检测到已安装的tailscale，跳过清理"
    fi

    # 始终清理二进制安装标记和自定义路径下的文件
    if [ -f "$TAILSCALE_MODE_MARKER" ]; then
        local bin_path
        bin_path=$(cat "$TAILSCALE_MODE_MARKER" 2>/dev/null | cut -d':' -f2)
        if [ -n "$bin_path" ] && [ "$bin_path" != "/usr/sbin" ]; then
            # 先恢复 init 中的标准路径，避免后续包安装 post-install 调用已删除的自定义路径
            if [ -f "/etc/init.d/tailscale" ]; then
                sed -i "s|${bin_path}/tailscaled|/usr/sbin/tailscaled|g" "/etc/init.d/tailscale" 2>/dev/null || true
            fi
            echo "[INFO]: 清理二进制安装文件: ${bin_path}"
            rm -f "${bin_path}/tailscale" "${bin_path}/tailscaled" 2>/dev/null || true
        fi
        rm -f "$TAILSCALE_MODE_MARKER" 2>/dev/null || true
        echo "[INFO]: 安装标记已清理"
    fi
}

# 函数：持久安装
# 函数：取消守护安装——终止整个后台进程组（含 wget/opkg 等子进程）并确认结束
guard_cancel() {
    # setsid 让后台任务成为独立进程组组长, 负 PID 可覆盖其全部子进程
    kill -TERM -"$guard_pid" 2>/dev/null
    kill -TERM "$guard_pid" 2>/dev/null
    local n=0
    while kill -0 "$guard_pid" 2>/dev/null && [ "$n" -lt 10 ]; do
        sleep 1
        n=$((n + 1))
    done
    kill -KILL -"$guard_pid" 2>/dev/null
    kill -KILL "$guard_pid" 2>/dev/null
    exit 130
}

# 函数：以独立会话（后台守护）重新执行安装，避免通过 SSH（尤其 Tailscale 连接）
# 操作时断线导致脚本被终止、安装中断。
# 参数：模式(persistent|temp|binary)、可选安装路径、可选"模式切换"标记
# 返回：守护任务退出码；2 表示无法守护（调用方继续前台执行）
guarded_install() {
    local mode="$1"
    local ipath="${2:-}"
    local from_mode="${3:-false}"
    local guard_cmd=""

    case "$mode" in
        persistent) guard_cmd="--persistent-install" ;;
        temp) guard_cmd="--temp-install" ;;
        binary) guard_cmd="--bin-install" ;;
        *) return 2 ;;
    esac

    if [ ! -f "$0" ]; then
        echo ""
        echo "[WARNING]: 无法确定脚本文件路径，跳过后台守护模式"
        echo "[WARNING]: 建议使用 nohup 或 tmux 运行本脚本，避免连接断开导致安装中断"
        return 2
    fi

    local guard_log="/tmp/tailscale-install.log"
    # 防止符号链接攻击：预置的符号链接会让 root 截断任意文件。
    # 无法创建安全替代文件时禁用日志输出，绝不回退到已知危险的路径
    if [ -L "$guard_log" ]; then
        guard_log="$(mktemp /tmp/tailscale-install.XXXXXX 2>/dev/null)"
        if [ -z "$guard_log" ]; then
            guard_log="/dev/null"
            echo "[WARNING]: 日志路径为符号链接且无法创建安全日志文件, 已禁用日志输出"
        fi
    fi
    : >"$guard_log" 2>/dev/null || true

    echo ""
    echo "[INFO]: 安装/更新过程将在后台独立会话中继续执行"
    echo "[INFO]: 通过 Tailscale 或 SSH 连接操作时, 中途断网不会中断安装"
    echo "[INFO]: 日志文件: $guard_log"

    GUARD_INSTALL_PATH="$ipath" TS_GUARDED_RUN=true TS_FROM_MODE="$from_mode" TS_PROXY_URL="$AVAILABLE_URL_HEAD" \
        setsid sh "$0" --variant "$TAILSCALE_VARIANT" $guard_cmd --yes >>"$guard_log" 2>&1 </dev/null &
    local guard_pid=$!
    # Ctrl-C/TERM 时终止整个后台进程组（含 wget/opkg 等子进程）并确认退出,
    # 避免"看似取消实则继续安装"
    trap 'guard_cancel' INT TERM
    echo "[INFO]: 后台任务已启动 (PID: $guard_pid), 正在执行..."
    echo ""
    local guard_waited=0
    while kill -0 "$guard_pid" 2>/dev/null && [ "$guard_waited" -lt 900 ]; do
        sleep 3
        guard_waited=$((guard_waited + 3))
    done
    if kill -0 "$guard_pid" 2>/dev/null; then
        echo ""
        echo "[WARNING]: 后台任务仍在运行（超过 15 分钟），可能在处理较慢的网络或重试"
        echo "[WARNING]: 请稍后重新连接设备，查看日志: $guard_log"
        trap - INT TERM
        return 1
    fi
    local guard_rc=0
    wait "$guard_pid" 2>/dev/null
    guard_rc=$?
    trap - INT TERM
    # 安装主体在后台子进程完成, 刷新前台状态变量; 否则菜单等后续流程使用过期状态
    check_tailscale_install_status 2>/dev/null || true
    echo ""
    echo "[INFO]: 安装/更新流程已结束（退出码: $guard_rc）, 日志末尾如下:"
    echo "----------------------------------------------------------"
    tail -n 20 "$guard_log" 2>/dev/null
    echo "----------------------------------------------------------"
    return "$guard_rc"
}

# 函数：按需把安装主体转为后台守护执行（供各安装函数在确认后调用）
# 返回：2 = 继续前台执行（已处于守护模式/cron 环境/无法守护）；其他 = 安装结果
maybe_guard_install() {
    local mode="$1"
    local ipath="${2:-}"
    local from_mode="${3:-false}"
    local grc

    if [ "${TS_GUARDED_RUN:-false}" = "true" ] || [ "${TS_NO_DAEMON:-false}" = "true" ]; then
        return 2
    fi

    guarded_install "$mode" "$ipath" "$from_mode"
    grc=$?
    if [ "$grc" = "2" ]; then
        return 2
    fi
    return "$grc"
}

persistent_install() {
    local confirm2persistent_install=$1
    local silent_install=$2

    if [ "$silent_install" != "true" ]; then
        echo "┌─ [WARNING]!!!请您确认以下信息:"
        echo "│"
        echo "│ 使用持久安装时, 请您确认您的openwrt的剩余空间至少大于"
        if [ "$TAILSCALE_VARIANT" = "full" ]; then
            echo "│ 30M, 推荐大于 35M (当前版本: $TAILSCALE_VARIANT)."
        else
            echo "│ "$TAILSCALE_FILE_SIZE", 推荐大于$(expr $TAILSCALE_FILE_SIZE \* 3)M."
        fi
        echo "│ 安装时产生任何错误, 您可以于:"
        echo "│ "$REPO_URL"/issues"
        echo "│ 提出反馈. 谢谢您的使用! /<3"
        echo "└─"
        echo ""
        read -n 1 -p "确认采用持久安装方式安装tailscale吗? (y/N): " choice

        if [ "$choice" != "Y" ] && [ "$choice" != "y" ]; then
            echo "[INFO]: 取消持久安装"
            return
        fi
    fi

    if [ "$TAILSCALE_VARIANT" = "full" ] && [ "$TAILSCALE_PERSISTENT_INSTALLABLE" != "true" ]; then
        echo "[ERROR]: full 变体解压后约 27-30M，当前可用空间不足（需 > 30M），已中止以避免破坏现有安装" >&2
        return 1
    fi

    # 通过 SSH（尤其是 Tailscale 连接）操作时，安装/更新过程会短暂断开网络。
    # 将安装主体放入独立会话执行，避免连接断开导致脚本被终止、安装中断。
    maybe_guard_install persistent "" "$confirm2persistent_install"
    local guard_result=$?
    if [ "$guard_result" != "2" ]; then
        return "$guard_result"
    fi

    # 切换模式时先停服务（此时旧 CLI 仍存在, down/logout 才能生效），再清理旧文件
    if [ "$confirm2persistent_install" = "true" ] || [ "${TS_FROM_MODE:-false}" = "true" ]; then
        echo "[INFO]: 停止现有tailscale服务..."
        tailscale_stoper
    fi

    echo ""
    clean_old_installation

    if [ "$confirm2persistent_install" = "true" ] || [ "${TS_FROM_MODE:-false}" = "true" ]; then
        echo "[INFO]: 清理临时文件..."
        rm -rf /tmp/tailscale
        rm -rf /tmp/tailscaled
        rm -rf /usr/sbin/tailscale
        rm -rf /usr/sbin/tailscaled
        echo "[INFO]: 临时文件清理完成"
        # 移除包管理器中的残留记录: 否则同版本重装会被跳过, 导致文件缺失
        pkg_remove_tailscale
    fi

    echo ""
    echo "[INFO]: 正在持久安装..."
    echo "[INFO]: 开始下载tailscale文件..."
    downloader

    # 若依赖包(kmod-tun/ca-bundle 等)尚未全部安装且当前无索引缓存，
    # 先刷新包管理器索引，避免全新刷机设备报 cannot find dependency kmod-tun
    local deps_ready=true
    if [ "$PACKAGE_MANAGER" = "opkg" ]; then
        for pkg in $PACKAGES_TO_CHECK; do
            opkg list-installed 2>/dev/null | grep -q "^$pkg " || { deps_ready=false; break; }
        done
        if ! $deps_ready; then
            echo "[INFO]: 检测到缺少运行依赖，刷新 opkg 软件源索引..."
            opkg update || true
        fi
    elif [ "$PACKAGE_MANAGER" = "apk" ]; then
        for pkg in $PACKAGES_TO_CHECK; do
            apk info 2>/dev/null | grep -q "^$pkg$" || { deps_ready=false; break; }
        done
        if ! $deps_ready; then
            echo "[INFO]: 检测到缺少运行依赖，刷新 apk 软件源索引..."
            apk update || true
        fi
    fi

    # 安装前停止服务：避免安装触发的 start 对运行中的 daemon 执行清理，
    # 导致地址与防火墙规则丢失（运行中的 daemon 不会因实例数据未变而被 procd 重启）
    echo "[INFO]: 安装前停止 tailscale 服务（网络会短暂中断）..."
    /etc/init.d/tailscale stop 2>/dev/null || true

    # 包管理器已记录 tailscale 但二进制缺失 (旧版本转换残留/安装中断):
    # 先清除记录, 否则同版本安装会被视为"已安装"跳过, 安装后验证必然失败
    if [ ! -f "/usr/sbin/tailscaled" ]; then
        if [ "$PACKAGE_MANAGER" = "apk" ] && apk info 2>/dev/null | grep -q "^tailscale$"; then
            echo "[INFO]: 检测到包管理器残留记录但文件缺失, 正在清除残留记录..."
            pkg_remove_tailscale
        elif [ "$PACKAGE_MANAGER" = "opkg" ] && opkg list-installed 2>/dev/null | grep -q "^tailscale "; then
            echo "[INFO]: 检测到包管理器残留记录但文件缺失, 正在清除残留记录..."
            pkg_remove_tailscale
        fi
    fi

    local apk_add_flags="--allow-untrusted --force-overwrite"
    if [ "$PACKAGE_MANAGER" = "apk" ] && apk add --help 2>&1 | grep -q -- '--force-reinstall'; then
        apk_add_flags="--force-reinstall $apk_add_flags"
    fi

    local install_success=false
    local install_attempt_range="1 2 3"

    for install_attempt in $install_attempt_range; do
        echo "[INFO]: 安装尝试 $install_attempt/3"
        if [ "$PACKAGE_MANAGER" = "opkg" ]; then
            echo "[INFO]: 安装/更新tailscale IPK包..."
            if opkg install --force-reinstall /tmp/$TAILSCALE_FILE.ipk; then
                install_success=true
                echo "[INFO]: IPK包安装成功"
                rm -f "/tmp/$TAILSCALE_FILE.ipk" "/tmp/$TAILSCALE_FILE.sha256"
                break
            else
                echo "[INFO]: IPK包安装失败，准备重试..."
            fi
        elif [ "$PACKAGE_MANAGER" = "apk" ]; then
            echo "[INFO]: 安装/更新tailscale APK包..."
            # OpenWrt 25.12.0 (apk-tools 3.0.2) 不支持 --force-reinstall；仅在支持时附加。
            # 若受反向依赖限制且同哈希文件未重写导致二进制缺失，则通过 apk extract 兜底恢复。
            # shellcheck disable=SC2086
            if apk add $apk_add_flags "/tmp/$TAILSCALE_FILE.apk"; then
                if [ ! -x "/usr/sbin/tailscaled" ]; then
                    echo "[INFO]: 检测到二进制未写入，正在从 APK 包恢复文件..."
                    local ts_extract_dir=""
                    ts_extract_dir="$(umask 077 && mktemp -d /tmp/ts-apk-extract.XXXXXX)" || ts_extract_dir=""
                    if [ -n "$ts_extract_dir" ] && [ -d "$ts_extract_dir" ]; then
                        if apk extract --allow-untrusted --destination "$ts_extract_dir" "/tmp/$TAILSCALE_FILE.apk"; then
                            if [ -f "$ts_extract_dir/usr/sbin/tailscaled" ] && [ ! -L "$ts_extract_dir/usr/sbin/tailscaled" ]; then
                                cp "$ts_extract_dir/usr/sbin/tailscaled" /usr/sbin/tailscaled.tmp.$$ 2>/dev/null \
                                    && chmod 755 /usr/sbin/tailscaled.tmp.$$ 2>/dev/null \
                                    && mv -f /usr/sbin/tailscaled.tmp.$$ /usr/sbin/tailscaled 2>/dev/null \
                                    || rm -f /usr/sbin/tailscaled.tmp.$$
                                ln -sf tailscaled /usr/sbin/tailscale 2>/dev/null || true
                            fi
                            if [ -f "$ts_extract_dir/etc/init.d/tailscale" ] && [ ! -L "$ts_extract_dir/etc/init.d/tailscale" ]; then
                                cp "$ts_extract_dir/etc/init.d/tailscale" /etc/init.d/tailscale.tmp.$$ 2>/dev/null \
                                    && chmod 755 /etc/init.d/tailscale.tmp.$$ 2>/dev/null \
                                    && mv -f /etc/init.d/tailscale.tmp.$$ /etc/init.d/tailscale 2>/dev/null \
                                    || rm -f /etc/init.d/tailscale.tmp.$$
                            fi
                            if [ ! -f "/etc/config/tailscale" ] && [ -f "$ts_extract_dir/etc/config/tailscale" ] && [ ! -L "$ts_extract_dir/etc/config/tailscale" ]; then
                                cp "$ts_extract_dir/etc/config/tailscale" /etc/config/tailscale 2>/dev/null || true
                            fi
                        fi
                        rm -rf "$ts_extract_dir"
                    fi
                fi
                if [ -x "/usr/sbin/tailscaled" ]; then
                    install_success=true
                    echo "[INFO]: APK包安装成功"
                    rm -f "/tmp/$TAILSCALE_FILE.apk" "/tmp/$TAILSCALE_FILE.sha256"
                    break
                else
                    echo "[INFO]: APK包安装后缺少 /usr/sbin/tailscaled，准备重试..."
                fi
            else
                echo "[INFO]: APK包安装失败，准备重试..."
            fi
        fi
    done

    if ! $install_success; then
        echo "[ERROR]: 包安装失败，已重试3次，可能原因：设备存储空间不足、网络连接异常或未知错误"
        echo "[ERROR]: 请检查设备存储空间、网络连接后重试"
        rm -f "/tmp/$TAILSCALE_FILE.ipk" "/tmp/$TAILSCALE_FILE.apk" "/tmp/$TAILSCALE_FILE.sha256"
        # 安装失败时尝试恢复原有的 tailscale 服务，避免设备失去连接、无法远程重试
        echo "[INFO]: 正在尝试恢复 tailscale 服务（使用原有版本）..."
        /etc/init.d/tailscale start 2>/dev/null || true
        exit 1
    fi

    # 被修改过的 /etc 文件会被包管理器保护: 新版本留在 .apk-new/.opkg-new,
    # 需提升为正式文件, 否则 init 脚本仍指向旧的自定义路径
    for pending in /etc/init.d/tailscale.apk-new /etc/init.d/tailscale.opkg-new; do
        if [ -f "$pending" ]; then
            mv -f "$pending" "/etc/init.d/tailscale" 2>/dev/null || true
            chmod +x "/etc/init.d/tailscale" 2>/dev/null || true
        fi
    done

    printf '%s\n' "$TAILSCALE_VARIANT" > "$TAILSCALE_VARIANT_MARKER" 2>/dev/null || true
    sync_cron_script_copy

    echo "[INFO]: 验证安装状态..."
    check_tailscale_install_status

    if [ "$TAILSCALE_INSTALL_STATUS" == "persistent" ] && [ "$IS_TAILSCALE_INSTALLED" == "true" ]; then
        echo "[INFO]: 持久安装完成!"
        echo "[INFO]: 正在启动tailscale服务..."
        # 仅在服务未运行时启动：包实际安装后 postinst 可能已经启动过服务，
        # 再次 start 会对运行中的 daemon 执行 cleanup，清掉地址与防火墙规则
        if ! pidof tailscaled >/dev/null 2>&1; then
            /etc/init.d/tailscale start 2>/dev/null || true
            sleep 2
        fi
        if ! pidof tailscaled >/dev/null 2>&1; then
            echo "[WARNING]: tailscale服务未能启动, 尝试再次启动..."
            /etc/init.d/tailscale start 2>/dev/null || true
            sleep 2
        fi
        if pidof tailscaled >/dev/null 2>&1; then
            echo "[INFO]: tailscale服务已启动"
        else
            echo "[WARNING]: tailscale服务未能启动, 请手动执行: /etc/init.d/tailscale start"
            exit 1
        fi

        if [ "$silent_install" != "true" ]; then
            echo ""
            echo "┌─ Tailscale安装&服务启动完成!!!"
            echo "│"
            echo "│ 现在您可以按照您希望的方式开始使用!"
            echo "│ 直接启动: tailscale up"
            echo "│ 安装后有任何无法使用的问题, 可以于:"
            echo "│ "$REPO_URL"/issues"
            echo "│ 提出反馈. 谢谢您的使用! /<3"
            echo "└─"
            echo ""
            echo ""
            echo "[INFO]: 正在重新初始化脚本, 请稍候..."
            init "" "false"
        fi
    else
        echo "[ERROR]: 持久安装失败，请检查安装日志"
        exit 1
    fi
}

# 函数：临时安装切换到持久安装
temp_to_persistent() {
    persistent_install "true"
}

# 函数：临时安装
# 函数：仅下载/恢复临时安装文件（开机后 /tmp 被清空时由 wrapper 调用）
# 不触碰配置、依赖与服务状态, 服务由外层 init 统一启停
temp_download_only() {
    if [ "$TAILSCALE_VARIANT" = "full" ]; then
        echo "[ERROR]: full 变体仅提供 .ipk/.apk 安装包，不支持临时安装" >&2
        exit 1
    fi
    local attempt_range="1 2 3"
    local attempt_timeout=20
    local sha_file="/tmp/tailscaled.sha256"
    local file_path="/tmp/tailscaled"
    local tmp_path="${file_path}.new"

    echo "[INFO]: 正在恢复临时安装文件 (仅下载)..."
    for attempt_times in $attempt_range; do
        echo "[INFO]: 下载尝试 $attempt_times/3"
        if ! wget -cO "$tmp_path" "${AVAILABLE_URL_HEAD}/${DEVICE_TARGET}/tailscaled"; then
            rm -f "$tmp_path"
            if [ "$attempt_times" = "3" ]; then
                echo "[ERROR]: tailscaled 三次下载均失败"
                exit 1
            fi
            continue
        fi

        wget -cO "$sha_file" --timeout="$attempt_timeout" "${AVAILABLE_URL_HEAD}/${DEVICE_TARGET}/bin.sha256"
        printf '%s' "$(cat "$sha_file" | tr -d '\n\r')" > "$sha_file"
        printf '  %s\n' "$tmp_path" >> "$sha_file"

        if [ ! -s "$sha_file" ] || ! sha256sum -c "$sha_file" >/dev/null 2>&1; then
            rm -f "$tmp_path" "$sha_file"
            if [ "$attempt_times" = "3" ]; then
                echo "[ERROR]: tailscaled 校验失败"
                exit 1
            fi
            sleep 3
        else
            rm -f "$sha_file"
            mv -f "$tmp_path" "$file_path"
            chmod +x "$file_path" 2>/dev/null || true
            ln -sf /tmp/tailscaled /tmp/tailscale
            echo "[INFO]: 临时安装文件恢复完成"
            return 0
        fi
    done
}

temp_install() {
    local confirm2temp_install=$1
    local silent_install=$2

    if [ "$TAILSCALE_VARIANT" = "full" ]; then
        echo "[ERROR]: full 变体仅提供 .ipk/.apk 安装包，不支持临时安装，请改用持久安装 (--persistent-install) 或指定 --variant standard / tiny" >&2
        exit 1
    fi

    if [ "$silent_install" != "true" ]; then
        echo "┌─ [WARNING]!!!请您确认以下信息:"
        echo "│"
        echo "│ 临时安装是将tailscale文件置于/tmp目录, /tmp目录会在重"
        echo "│ 启设备后清空. 如果该脚本在重启后重新下载tailscale失败"
        echo "│ 则tailscale将无法正常使用, 您所有依托于tailscale的服"
        echo "│ 务都将失效, 请您明悉并确定该讯息, 以免造成损失. 谢谢!"
        echo "│ 如果可以持久安装，推荐您采取持久安装方式!"
        echo "│ 安装时产生任何错误, 您可以于:"
        echo "│ "$REPO_URL"/issues"
        echo "│ 提出反馈. 谢谢您的使用! /<3"
        echo "└─"
        echo ""
        read -n 1 -p "确认采用临时安装方式安装tailscale吗? (y/N): " choice

        if [ "$choice" != "Y" ] && [ "$choice" != "y" ]; then
            echo "[INFO]: 取消临时安装"
            return
        fi
    fi

    # 通过 SSH（尤其 Tailscale 连接）操作时网络会短暂中断，安装主体放入独立会话执行
    maybe_guard_install temp "" "$confirm2temp_install"
    local guard_result=$?
    if [ "$guard_result" != "2" ]; then
        return "$guard_result"
    fi

    # 切换模式时先停服务（此时旧 CLI 仍存在, down/logout 才能生效），再清理旧文件
    if [ "$confirm2temp_install" = "true" ] || [ "${TS_FROM_MODE:-false}" = "true" ]; then
        echo "[INFO]: 停止现有tailscale服务..."
        tailscale_stoper
    fi

    echo ""
    clean_old_installation

    if [ "$confirm2temp_install" = "true" ] || [ "${TS_FROM_MODE:-false}" = "true" ]; then
        echo "[INFO]: 清理持久安装文件..."
        rm -rf /usr/sbin/tailscale
        rm -rf /usr/sbin/tailscaled
        echo "[INFO]: 持久安装文件清理完成"
        # 移除包管理器中的残留记录: 否则同版本重装会被跳过, 导致文件缺失
        pkg_remove_tailscale
    fi

    echo ""
    echo "[INFO]: 正在临时安装..."

    local attempt_range="1 2 3"
    local attempt_timeout=20

    local sha_file="/tmp/tailscaled.sha256"
    local file_path="/tmp/tailscaled"
    # 先下载到临时文件、校验通过后再原子替换目标：
    # 直接写入正在运行的二进制会因 Text file busy 失败，失败清理还会破坏正在运行的服务
    local tmp_path="${file_path}.new"

    for attempt_times in $attempt_range; do
        echo "[INFO]: 下载尝试 $attempt_times/3"
        echo "[INFO]: 下载tailscaled二进制文件..."
        if ! wget -cO "$tmp_path" "${AVAILABLE_URL_HEAD}/${DEVICE_TARGET}/tailscaled"; then
            rm -f "$tmp_path"
            if [ "$attempt_times" == "3" ]; then
                echo "[ERROR]: tailscaled 三次下载均失败，可能原因：网络连接异常或代理不可用"
                echo "[ERROR]: 请检查网络连接后重试"
                exit 1
            fi
            echo "[INFO]: 下载失败，准备重试..."
            continue
        fi

        echo "[INFO]: 下载配置文件和初始化脚本..."
        wget -cO "$sha_file" --timeout="$attempt_timeout"  "${AVAILABLE_URL_HEAD}/${DEVICE_TARGET}/bin.sha256"
        # 已有配置保留: 仅在首次安装时写入默认配置, 避免覆盖用户自定义设置
        if [ ! -f "/etc/config/tailscale" ]; then
            wget -O "/etc/config/tailscale" --timeout="$attempt_timeout" "${AVAILABLE_URL_HEAD}/${DEVICE_TARGET}/tailscale.conf"
        fi
        # init 脚本无校验: 全量覆盖下载, 避免 -c 续传在已有文件上追加损坏内容
        wget -O  "/etc/init.d/tailscale" --timeout="$attempt_timeout" "${AVAILABLE_URL_HEAD}/${DEVICE_TARGET}/tailscale.init"

        printf '%s' "$(cat "$sha_file" | tr -d '\n\r')" > "$sha_file"
        printf '  %s\n' "$tmp_path" >> "$sha_file"

        echo "[INFO]: 验证文件完整性..."
        if [ ! -s "$sha_file" ] || ! sha256sum -c "$sha_file" >/dev/null 2>&1; then
            rm -f "$tmp_path" "$sha_file"
            if [ "$attempt_times" == "3" ]; then
                echo "[ERROR]: tailscaled 文件三次下载均失败，可能原因：文件损坏或网络不稳定"
                echo "[ERROR]: 请检查网络后重试"
                exit 1
            fi
            echo "[INFO]: tailscaled 文件校验不通过，正在尝试重新下载..."
            sleep 3
        else
            echo "[INFO]: tailscaled 文件校验通过!"
            rm -f "$sha_file"
            mv -f "$tmp_path" "$file_path"
            chmod +x "$file_path" 2>/dev/null || true
            break
        fi
    done

    echo "[INFO]: 创建启动脚本..."
    echo "$TMP_TAILSCALE" > /usr/sbin/tailscale
    cat > /usr/sbin/tailscaled <<EOF
#!/bin/sh
set -e
if [ -f "/tmp/tailscaled" ]; then
    exec /tmp/tailscaled "\$@"
else
    # /tmp 被清空(如重启后): 只下载恢复文件, 服务由外层 init 统一启停
    /usr/sbin/install.sh --variant ${TAILSCALE_VARIANT} --tempinstall --download-only
    exec /tmp/tailscaled "\$@"
fi
EOF
    ln -sf /tmp/tailscaled /tmp/tailscale
    printf '%s\n' "$TAILSCALE_VARIANT" > "$TAILSCALE_VARIANT_MARKER" 2>/dev/null || true
    sync_cron_script_copy

    # 固化当前脚本到 root 专属路径: /tmp 被清空后 /usr/sbin/tailscaled
    # 包装脚本会调用 /usr/sbin/install.sh 自动重下
    if [ -f "$0" ] && cp "$0" /usr/sbin/install.sh 2>/dev/null; then
        chmod 755 /usr/sbin/install.sh 2>/dev/null || true
    fi

    # 依赖包(kmod-tun 等)对临时安装同样必需, CLI 与菜单安装保持一致
    if [ "$PACKAGE_MANAGER" = "opkg" ] || [ "$PACKAGE_MANAGER" = "apk" ]; then
        echo "[INFO]: 安装依赖包..."
        local pkg_install_success=false
        local pkg_attempt_range="1 2 3"

        for pkg_attempt in $pkg_attempt_range; do
            echo "[INFO]: 依赖包安装尝试 $pkg_attempt/3"
            if [ "$PACKAGE_MANAGER" = "opkg" ]; then
                # 先检查依赖是否已齐全: 已齐全时无需访问包源, 避免包源不可达阻断安装
                local deps_ready=true
                for pkg in $PACKAGES_TO_CHECK; do
                    opkg list-installed 2>/dev/null | grep -q "^$pkg " || { deps_ready=false; break; }
                done
                if $deps_ready; then
                    pkg_install_success=true
                    echo "[INFO]: 所有依赖包已安装, 跳过包源更新"
                    break
                fi

                echo "[INFO]: 更新opkg包列表..."
                opkg update || continue
                echo "[INFO]: 安装依赖包: $PACKAGES_TO_CHECK"
                opkg install $PACKAGES_TO_CHECK || continue

                local all_installed=true
                for pkg in $PACKAGES_TO_CHECK; do
                    opkg list-installed | grep -q "^$pkg " || { all_installed=false; break; }
                done

                if $all_installed; then
                    pkg_install_success=true
                    echo "[INFO]: 所有依赖包安装成功"
                    break
                fi
            elif [ "$PACKAGE_MANAGER" = "apk" ]; then
                # 先检查依赖是否已齐全: 已齐全时无需访问包源, 避免包源不可达阻断安装
                local deps_ready=true
                for pkg in $PACKAGES_TO_CHECK; do
                    apk info 2>/dev/null | grep -q "^$pkg$" || { deps_ready=false; break; }
                done
                if $deps_ready; then
                    pkg_install_success=true
                    echo "[INFO]: 所有依赖包已安装, 跳过包源更新"
                    break
                fi

                echo "[INFO]: 更新apk包列表..."
                apk update || continue
                echo "[INFO]: 安装依赖包: $PACKAGES_TO_CHECK"
                apk add --no-cache $PACKAGES_TO_CHECK || continue

                local all_installed=true
                for pkg in $PACKAGES_TO_CHECK; do
                    apk info | grep -q "^$pkg$" || { all_installed=false; break; }
                done

                if $all_installed; then
                    pkg_install_success=true
                    echo "[INFO]: 所有依赖包安装成功"
                    break
                fi
            fi
        done

        if ! $pkg_install_success; then
            echo "[ERROR]: 依赖包安装失败，已重试3次，可能原因：网络连接异常或包源不可用"
            exit 1
        fi
    fi

    echo "[INFO]: 设置文件权限..."
    chmod +x /etc/init.d/tailscale
    chmod +x /usr/sbin/tailscale
    chmod +x /usr/sbin/tailscaled
    chmod +x /tmp/tailscale
    chmod +x /tmp/tailscaled

    echo "[INFO]: 临时安装完成!"
    echo "[INFO]: 正在启动tailscale服务..."

    /etc/init.d/tailscale enable
    # 完整重启：更新场景下先停止旧进程再启动新二进制，
    # 避免对运行中的 daemon 执行 cleanup（清掉地址与防火墙规则）
    /etc/init.d/tailscale restart 2>/dev/null || /etc/init.d/tailscale start 2>/dev/null || true

    sleep 3

    if pidof tailscaled >/dev/null 2>&1; then
        echo "[INFO]: tailscale服务已启动"
    else
        echo "[WARNING]: tailscale服务未能启动, 请手动执行: /etc/init.d/tailscale restart"
        exit 1
    fi

    sleep 2
    check_tailscale_install_status

    if [ "$TAILSCALE_INSTALL_STATUS" == "temp" ] && [ "$IS_TAILSCALE_INSTALLED" == "true" ]; then
        if [ "$silent_install" != "true" ]; then
            echo "[INFO]: tailscale服务启动完成"
            echo ""
            echo "┌─ Tailscale安装&服务启动完成!!!"
            echo "│"
            echo "│ 现在您可以按照您希望的方式开始使用!"
            echo "│ 直接启动: tailscale up"
            echo "│ 安装后有任何无法使用的问题, 可以于:"
            echo "│ "$REPO_URL"/issues"
            echo "│ 提出反馈. 谢谢您的使用! /<3"
            echo "└─"
            echo ""
            echo "[INFO]: 正在重新初始化脚本, 请稍候..."
            init "" "false"
        fi
    else
        echo "[ERROR]: 临时安装失败，请检查安装日志"
        exit 1
    fi
}

# 函数：持久安装切换到临时安装
persistent_to_temp() {
    temp_install "true"
}

# ──────────────────────────────────────────────
# 二进制安装模式
# ──────────────────────────────────────────────

# 函数：校验安装路径有效性
validate_install_path() {
    local path="$1"

    # 空路径检查 (前面已兜底)
    if [ -z "$path" ]; then
        echo "[ERROR]: 安装路径为空"
        return 1
    fi

    # 仅允许安全字符, 避免特殊字符破坏标记解析/sed 替换/命令拼接
    case "$path" in
        *[!A-Za-z0-9_./-]*)
            echo "[ERROR]: 安装路径仅允许字母/数字/._- 字符: ${path}"
            return 1
            ;;
    esac

    # 系统关键目录白名单 - 禁止安装到这些目录
    local blocked_paths="/ /bin /boot /dev /etc /lib /proc /sbin /sys /usr /usr/bin /usr/lib /var /rom /overlay"
    for bp in $blocked_paths; do
        if [ "$path" = "$bp" ] || [ "$path" = "${bp}/" ]; then
            echo "[ERROR]: 禁止安装到系统关键目录: ${path}"
            return 1
        fi
    done

    # 检查路径中是否存在非目录文件 (逐级检查)
    local check_path=""
    local parts
    local IFS='/'
    for part in $path; do
        [ -z "$part" ] && continue
        check_path="${check_path}/${part}"
        if [ -e "$check_path" ] && [ ! -d "$check_path" ]; then
            echo "[ERROR]: 路径 ${check_path} 已存在且不是一个目录"
            return 1
        fi
    done

    # 尝试检查父目录是否可写入
    local parent_dir
    if [ -d "$path" ]; then
        parent_dir="$path"
    else
        parent_dir=$(dirname "$path" 2>/dev/null)
        # 如果父目录不存在，继续向上找
        while [ ! -d "$parent_dir" ] && [ "$parent_dir" != "/" ]; do
            parent_dir=$(dirname "$parent_dir" 2>/dev/null)
        done
    fi

    if [ -d "$parent_dir" ]; then
        if [ ! -w "$parent_dir" ]; then
            echo "[ERROR]: 父目录 ${parent_dir} 不可写入, 请检查权限"
            return 1
        fi
    fi

    echo "[INFO]: 路径校验通过: ${path}"
    return 0
}

# 函数：二进制安装
# 函数：下载 binary 模式所需的配置与 init 脚本（普通/紧凑两条替换路径共用）
# 先下载到临时文件并校验, 成功后才原子替换; 失败时保留原文件并中止更新,
# 避免中断的下载损坏现有脚本导致服务无法启动
binary_fetch_support_files() {
    local attempt_timeout=20
    local dl_tmp="/tmp/tailscale-support.download"
    local attempt_times

    echo "[INFO]: 下载配置文件和初始化脚本..."

    # 配置仅在不存在时写入, 同样先临时下载校验
    if [ ! -f "/etc/config/tailscale" ]; then
        local cfg_ok="false"
        for attempt_times in 1 2 3; do
            rm -f "$dl_tmp"
            if wget -O "$dl_tmp" --timeout="$attempt_timeout" "${AVAILABLE_URL_HEAD}/${DEVICE_TARGET}/tailscale.conf" \
                && [ -s "$dl_tmp" ]; then
                cfg_ok="true"
                break
            fi
            rm -f "$dl_tmp"
            sleep 2
        done
        if [ "$cfg_ok" = "true" ] \
            && cp "$dl_tmp" "/etc/config/tailscale.new" 2>/dev/null \
            && [ -s "/etc/config/tailscale.new" ] \
            && mv -f "/etc/config/tailscale.new" "/etc/config/tailscale" 2>/dev/null; then
            rm -f "$dl_tmp"
        else
            rm -f "$dl_tmp" "/etc/config/tailscale.new"
            echo "[ERROR]: 配置文件下载失败, 已中止更新"
            exit 1
        fi
    fi

    # init 脚本先下载到临时文件并校验(非空 + 语法), 成功后才替换
    for attempt_times in 1 2 3; do
        rm -f "$dl_tmp"
        if wget -O "$dl_tmp" --timeout="$attempt_timeout" "${AVAILABLE_URL_HEAD}/${DEVICE_TARGET}/tailscale.init" \
            && [ -s "$dl_tmp" ] && sh -n "$dl_tmp" 2>/dev/null; then
            if cp "$dl_tmp" "/etc/init.d/tailscale.new" 2>/dev/null \
                && [ -s "/etc/init.d/tailscale.new" ] \
                && mv -f "/etc/init.d/tailscale.new" "/etc/init.d/tailscale" 2>/dev/null; then
                chmod +x "/etc/init.d/tailscale" 2>/dev/null || true
                rm -f "$dl_tmp"
                return 0
            fi
            rm -f "/etc/init.d/tailscale.new"
        fi
        rm -f "$dl_tmp"
        sleep 2
    done

    echo "[ERROR]: init 脚本下载或校验失败, 已中止更新"
    echo "[ERROR]: 现有 init 脚本未被破坏"
    exit 1
}

# 函数：紧凑替换关键阶段收到取消信号时, 先回滚旧程序并恢复服务再退出
# (在 binary_tight_replace 的破坏性替换阶段安装为 TERM/INT trap)
tight_cancel_rollback() {
    trap '' TERM INT
    echo "[WARNING]: 收到取消信号, 正在回滚旧程序并恢复服务..."
    local target="$BINARY_TIGHT_PATH"
    rm -f /tmp/tailscaled.stage /tmp/tailscaled.stage.sha256
    ubus call service delete '{"name":"tailscale"}' 2>/dev/null || true
    for p in $(pidof tailscaled); do
        kill "$p" 2>/dev/null || true
    done
    sleep 1
    if [ -n "$BINARY_ROLLBACK_FILE" ] && [ -f "$BINARY_ROLLBACK_FILE" ] && [ -n "$target" ]; then
        rm -f "${target}.new"
        rm -f "$target"
        if cp "$BINARY_ROLLBACK_FILE" "${target}.new" 2>/dev/null \
            && [ "$(wc -c < "${target}.new" 2>/dev/null || echo 0)" = "$(wc -c < "$BINARY_ROLLBACK_FILE" 2>/dev/null || echo 1)" ] \
            && mv -f "${target}.new" "$target" 2>/dev/null; then
            chmod +x "$target" 2>/dev/null || true
            rm -f "$BINARY_ROLLBACK_FILE"
            BINARY_ROLLBACK_FILE=""
            /etc/init.d/tailscale start 2>/dev/null || true
            echo "[INFO]: 已回滚旧程序并恢复服务"
        else
            rm -f "${target}.new"
            echo "[WARNING]: 回滚落盘失败, 请手动恢复: cp $BINARY_ROLLBACK_FILE $target"
        fi
    else
        echo "[WARNING]: 无回滚副本可用"
    fi
    exit 130
}

# 函数：紧凑替换 binary 二进制（目标空间不足直接下载时使用）
# 流程: /tmp 暂存下载并校验 -> 下载配置/init -> 备份旧程序(必须成功) ->
#       停服务 -> 删旧释放空间 -> 落盘并校验 -> 保留备份供外层启动验证
# 失败时恢复旧程序并退出
binary_tight_replace() {
    local attempt_range="1 2 3"
    local attempt_timeout=20
    local file_path="${install_path}/tailscaled"
    local stage="/tmp/tailscaled.stage"
    local rollback="/tmp/tailscaled.rollback"
    local sha_file="/tmp/tailscaled.stage.sha256"
    local final_tmp="${file_path}.new"
    local expected_sha=""
    local got=0

    BINARY_ROLLBACK_FILE=""
    rm -f "$stage" "$sha_file"

    for attempt_times in $attempt_range; do
        echo "[INFO]: 下载尝试 $attempt_times/3 (暂存到 /tmp)"
        if ! wget -cO "$stage" "${AVAILABLE_URL_HEAD}/${DEVICE_TARGET}/tailscaled"; then
            rm -f "$stage"
            if [ "$attempt_times" = "3" ]; then
                echo "[ERROR]: tailscaled 三次下载均失败，可能原因：网络连接异常或代理不可用"
                echo "[ERROR]: 旧程序未受影响, 服务保持运行"
                exit 1
            fi
            continue
        fi

        wget -cO "$sha_file" --timeout="$attempt_timeout" "${AVAILABLE_URL_HEAD}/${DEVICE_TARGET}/bin.sha256"
        expected_sha=$(cat "$sha_file" 2>/dev/null | tr -d '\n\r')
        printf '%s' "$expected_sha" > "$sha_file"
        printf '  %s\n' "$stage" >> "$sha_file"

        if [ -z "$expected_sha" ] || ! sha256sum -c "$sha_file" >/dev/null 2>&1; then
            rm -f "$stage" "$sha_file"
            expected_sha=""
            if [ "$attempt_times" = "3" ]; then
                echo "[ERROR]: tailscaled 文件校验失败"
                echo "[ERROR]: 旧程序未受影响, 服务保持运行"
                exit 1
            fi
            sleep 3
        else
            echo "[INFO]: 暂存文件校验通过"
            break
        fi
    done
    rm -f "$sha_file"

    # 配置与 init 脚本 (与普通路径共用同一初始化流程)
    binary_fetch_support_files

    # 有旧程序时必须先备份成功, 否则不允许进入破坏性替换
    if [ -f "$file_path" ]; then
        rm -f "$rollback"
        if cp "$file_path" "$rollback" 2>/dev/null && [ -f "$rollback" ] && [ -s "$rollback" ]; then
            BINARY_ROLLBACK_FILE="$rollback"
            BINARY_TIGHT_PATH="$file_path"
            echo "[INFO]: 已备份旧程序用于回滚"
        else
            rm -f "$rollback" "$stage"
            echo "[ERROR]: 无法备份旧程序, 为避免更新失败后失去可用的 tailscale, 已终止"
            echo "[ERROR]: 旧程序未受影响, 服务保持运行"
            exit 1
        fi
    fi

    # 关键替换阶段: 收到 TERM/INT 时先回滚并恢复服务再退出, 避免留下缺失的二进制
    if [ -n "$BINARY_ROLLBACK_FILE" ]; then
        trap 'tight_cancel_rollback' TERM INT
    fi

    echo "[INFO]: 停止服务并替换二进制 (请勿断电)..."
    /etc/init.d/tailscale stop 2>/dev/null || true
    sleep 1
    # 确认服务已停止: 旧文件的磁盘块只有在进程退出后才会释放, 空间检查依赖这一点
    if pidof tailscaled >/dev/null 2>&1; then
        for p in $(pidof tailscaled); do
            kill "$p" 2>/dev/null || true
        done
        sleep 1
    fi
    if pidof tailscaled >/dev/null 2>&1; then
        echo "[ERROR]: 服务未能停止, 已终止替换 (旧程序未受影响)"
        rm -f "$stage"
        if [ -n "$BINARY_ROLLBACK_FILE" ]; then
            rm -f "$BINARY_ROLLBACK_FILE"
            BINARY_ROLLBACK_FILE=""
        fi
        exit 1
    fi
    rm -f "$file_path"

    for attempt_times in $attempt_range; do
        if cp "$stage" "$final_tmp" 2>/dev/null \
            && [ "$(sha256sum "$final_tmp" 2>/dev/null | awk '{print $1}')" = "$expected_sha" ]; then
            mv -f "$final_tmp" "$file_path" 2>/dev/null && got=1 && break
        fi
        echo "[WARNING]: 落盘失败或校验不一致, 重试 $attempt_times/3"
        rm -f "$final_tmp"
        sleep 1
    done

    if [ "$got" = "1" ]; then
        chmod +x "$file_path" 2>/dev/null || true
        rm -f "$stage"
        echo "[INFO]: 紧凑替换完成 (启动验证前保留回滚备份)"
        return 0
    fi

    echo "[ERROR]: 新二进制落盘失败"
    if [ -n "$BINARY_ROLLBACK_FILE" ] && [ -f "$BINARY_ROLLBACK_FILE" ]; then
        echo "[INFO]: 正在回滚旧程序..."
        # 先删除新文件释放空间, 否则回滚副本可能因空间不足落盘失败
        rm -f "$file_path"
        if cp "$BINARY_ROLLBACK_FILE" "$final_tmp" 2>/dev/null \
            && [ "$(wc -c < "$final_tmp" 2>/dev/null || echo 0)" = "$(wc -c < "$BINARY_ROLLBACK_FILE" 2>/dev/null || echo 1)" ] \
            && mv -f "$final_tmp" "$file_path" 2>/dev/null; then
            chmod +x "$file_path" 2>/dev/null || true
            rm -f "$BINARY_ROLLBACK_FILE"
            BINARY_ROLLBACK_FILE=""
            /etc/init.d/tailscale start 2>/dev/null || true
            echo "[INFO]: 已回滚旧程序并恢复服务"
        else
            rm -f "$final_tmp"
            echo "[WARNING]: 回滚落盘失败 (可能空间不足), 请手动恢复: cp $BINARY_ROLLBACK_FILE $file_path"
        fi
    else
        echo "[WARNING]: 无回滚副本; 已验证的新程序仍在 $stage, 可手动复制到 $file_path"
    fi
    exit 1
}

binary_install() {
    local confirm2binary_install=$1
    local silent_install=$2

    if [ "$TAILSCALE_VARIANT" = "full" ]; then
        echo "[ERROR]: full 变体仅提供 .ipk/.apk 安装包，不支持二进制安装，请改用持久安装 (--persistent-install) 或指定 --variant standard / tiny" >&2
        exit 1
    fi

    # 确定安装路径
    local install_path="${GUARD_INSTALL_PATH:-${CUSTOM_INSTALL_PATH:-/usr/sbin}}"
    # 仅当 CUSTOM_INSTALL_PATH 与 GUARD_INSTALL_PATH 都未设置时才从标记文件恢复路径：
    # 守护子进程通过 GUARD_INSTALL_PATH 显式携带新路径，不能被旧标记覆盖
    if [ -z "$CUSTOM_INSTALL_PATH" ] && [ -z "$GUARD_INSTALL_PATH" ] && [ -f "$TAILSCALE_MODE_MARKER" ]; then
        local marker_path
        marker_path=$(cat "$TAILSCALE_MODE_MARKER" 2>/dev/null | cut -d':' -f2)
        if [ -n "$marker_path" ]; then
            install_path="$marker_path"
            echo "[INFO]: 从标记文件恢复安装路径: ${install_path}"
        fi
    fi
    # 确保是绝对路径
    if ! echo "$install_path" | grep -q "^/"; then
        install_path="$(cd "$(pwd)" 2>/dev/null; pwd)/${install_path}"
    fi
    if [ -z "$install_path" ]; then
        install_path="/usr/sbin"
    fi

    # 校验路径有效性
    validate_install_path "$install_path" || exit 1

    if [ "$silent_install" != "true" ]; then
        echo "┌─ [WARNING]!!!请您确认以下信息:"
        echo "│"
        echo "│ 二进制安装模式将直接下载 tailscaled 可执行文件到指定路径"
        if [ -n "$CUSTOM_INSTALL_PATH" ]; then
            echo "│ 安装路径: ${install_path}"
            echo "│ 请确保该路径所在设备有足够空间(至少 ${TAILSCALE_FILE_SIZE}M; 不足时将自动使用紧凑替换)"
        fi
        echo "│ 此模式不使用 opkg/apk 包管理器进行安装"
        echo "│ 但仍会尝试通过包管理器安装依赖库"
        echo "│ 如果包管理器不可用，您需要手动安装以下依赖："
        echo "│   ${PACKAGES_TO_CHECK}"
        echo "│ 安装时产生任何错误, 您可以于:"
        echo "│ ${REPO_URL}/issues"
        echo "│ 提出反馈. 谢谢您的使用! /<3"
        echo "└─"
        echo ""
        read -n 1 -p "确认采用二进制安装方式安装tailscale吗? (y/N): " choice

        if [ "$choice" != "Y" ] && [ "$choice" != "y" ]; then
            echo "[INFO]: 取消二进制安装"
            return
        fi
    fi

    # 创建安装目录
    mkdir -p "${install_path}" 2>/dev/null || {
        echo "[ERROR]: 无法创建安装目录 ${install_path}"
        echo "[ERROR]: 请检查路径权限"
        exit 1
    }

    # 检查目标路径可用空间 (在进入后台守护前完成, 保证交互用户能看到警告)
    # df 的空闲空间已排除旧文件占用, 直接替换只需额外容纳新文件;
    # 不足时若 /tmp 能同时暂存新文件并备份旧程序, 则使用紧凑替换方案
    local target_avail=$(df -Pk "${install_path}" 2>/dev/null | awk 'NR==2 {print $(NF-2)}')
    local tight_replace="false"
    local need_kb=$((TAILSCALE_FILE_SIZE * 1024))
    local old_kb=0
    if [ -f "${install_path}/tailscaled" ]; then
        old_kb=$(( $(wc -c < "${install_path}/tailscaled" 2>/dev/null || echo 0) / 1024 ))
    fi
    if [ -n "$target_avail" ] && [ "$target_avail" -lt "$((need_kb + 1024))" ] 2>/dev/null; then
        echo "[WARNING]: 目标路径 ${install_path} 可用空间不足 (需要约 ${TAILSCALE_FILE_SIZE}M 用于下载新文件)"
        echo "[WARNING]: 当前可用: $((target_avail / 1024))M"
        local target_dev tmp_dev tmp_avail
        target_dev=$(df -Pk "${install_path}" 2>/dev/null | awk 'NR==2 {print $1}')
        tmp_dev=$(df -Pk /tmp 2>/dev/null | awk 'NR==2 {print $1}')
        tmp_avail=$(df -Pk /tmp 2>/dev/null | awk 'NR==2 {print $(NF-2)}')
        if [ -n "$tmp_dev" ] && [ "$tmp_dev" != "$target_dev" ] \
            && [ -n "$tmp_avail" ] && [ "$tmp_avail" -ge "$((need_kb + old_kb + 2048))" ] 2>/dev/null \
            && [ $((target_avail + old_kb)) -ge $((need_kb + 1024)) ] 2>/dev/null; then
            tight_replace="true"
            echo "[WARNING]: 将使用紧凑替换方案 (先经 /tmp 暂存校验并备份旧程序, 再删除旧程序并落盘)"
            echo "[WARNING]: 更新期间请勿断电或强制重启, 否则 tailscale 可能无法启动"
        else
            echo "[ERROR]: 目标空间不足, 且 /tmp 无法暂存新文件并备份旧程序 (需与目标为不同文件系统且有足够空间)"
            echo "[ERROR]: 请释放目标路径空间 (或改用 USB 存储) 后重试"
            exit 1
        fi
    fi

    # 通过 SSH（尤其 Tailscale 连接）操作时网络会短暂中断，安装主体放入独立会话执行
    maybe_guard_install binary "$install_path" "$confirm2binary_install"
    local guard_result=$?
    if [ "$guard_result" != "2" ]; then
        return "$guard_result"
    fi

    # 切换模式时先停服务（此时旧 CLI 仍存在, down/logout 才能生效），再清理旧文件
    if [ "$confirm2binary_install" = "true" ] || [ "${TS_FROM_MODE:-false}" = "true" ]; then
        echo "[INFO]: 停止现有tailscale服务..."
        tailscale_stoper
    fi

    echo ""
    # 同模式更新不预先删除旧二进制: 下载校验成功后由 mv 原子替换接管,
    # 下载失败时旧程序仍可继续服务 (仅切换模式时清理旧安装)
    if [ "$confirm2binary_install" = "true" ] || [ "${TS_FROM_MODE:-false}" = "true" ]; then
        clean_old_installation
    fi

    if [ "$confirm2binary_install" = "true" ] || [ "${TS_FROM_MODE:-false}" = "true" ]; then
        echo "[INFO]: 清理旧安装文件..."
        rm -rf /tmp/tailscale /tmp/tailscaled
        echo "[INFO]: 清理完成"
        # 移除包管理器中的残留记录: 否则同版本重装会被跳过, 导致文件缺失
        pkg_remove_tailscale
    fi

    echo ""
    echo "[INFO]: 正在二进制安装..."
    echo "[INFO]: 安装路径: ${install_path}"

    local attempt_range="1 2 3"
    local attempt_timeout=20

    local sha_file="/tmp/tailscaled.sha256"
    local file_path="${install_path}/tailscaled"
    # 先下载到临时文件、校验通过后再原子替换目标（同 temp 模式的原因）
    local tmp_path="${file_path}.new"
    BINARY_ROLLBACK_FILE=""

    if [ "$tight_replace" = "true" ]; then
        # 目标空间不足 2 倍: 紧凑替换 (经 /tmp 暂存, 内部处理失败回滚)
        binary_tight_replace
    else
    for attempt_times in $attempt_range; do
        echo "[INFO]: 下载尝试 $attempt_times/3"
        echo "[INFO]: 下载tailscaled二进制文件..."
        if ! wget -cO "$tmp_path" "${AVAILABLE_URL_HEAD}/${DEVICE_TARGET}/tailscaled"; then
            rm -f "$tmp_path"
            if [ "$attempt_times" = "3" ]; then
                echo "[ERROR]: tailscaled 三次下载均失败，可能原因：网络连接异常或代理不可用"
                echo "[ERROR]: 请检查网络连接后重试"
                exit 1
            fi
            echo "[INFO]: 下载失败，准备重试..."
            continue
        fi

        wget -cO "$sha_file" --timeout="$attempt_timeout" "${AVAILABLE_URL_HEAD}/${DEVICE_TARGET}/bin.sha256"
        # 配置与 init 脚本 (与紧凑路径共用同一初始化流程)
        binary_fetch_support_files

        printf '%s' "$(cat "$sha_file" | tr -d '\n\r')" > "$sha_file"
        printf '  %s\n' "$tmp_path" >> "$sha_file"

        echo "[INFO]: 验证文件完整性..."
        if [ ! -s "$sha_file" ] || ! sha256sum -c "$sha_file" >/dev/null 2>&1; then
            rm -f "$tmp_path" "$sha_file"
            if [ "$attempt_times" = "3" ]; then
                echo "[ERROR]: tailscaled 文件三次下载均失败，可能原因：文件损坏或网络不稳定"
                echo "[ERROR]: 请检查网络后重试"
                exit 1
            fi
            echo "[INFO]: tailscaled 文件校验不通过，正在尝试重新下载..."
            sleep 3
        else
            echo "[INFO]: tailscaled 文件校验通过!"
            rm -f "$sha_file"
            mv -f "$tmp_path" "$file_path"
            chmod +x "$file_path" 2>/dev/null || true
            break
        fi
    done
    fi

    # 设置可执行权限
    chmod +x "$file_path" 2>/dev/null

    # 创建安装模式标记
    echo "binary:${install_path}" > "$TAILSCALE_MODE_MARKER" 2>/dev/null || true
    printf '%s\n' "$TAILSCALE_VARIANT" > "$TAILSCALE_VARIANT_MARKER" 2>/dev/null || true
    sync_cron_script_copy

    # 在安装路径下创建 tailscale -> tailscaled 符号链接
    ln -sf "tailscaled" "${install_path}/tailscale" 2>/dev/null || true

    # 如果安装路径不是 /usr/sbin，在 /usr/sbin 下创建符号链接指向实际位置
    if [ "$install_path" != "/usr/sbin" ]; then
        ln -sf "${install_path}/tailscaled" "/usr/sbin/tailscaled" 2>/dev/null || true
        ln -sf "${install_path}/tailscale" "/usr/sbin/tailscale" 2>/dev/null || true
    fi

    # 安装依赖包（如果包管理器可用）
    if [ -n "$PACKAGE_MANAGER" ]; then
        echo "[INFO]: 安装依赖包..."
        local pkg_install_success=false
        local pkg_attempt_range="1 2 3"

        for pkg_attempt in $pkg_attempt_range; do
            echo "[INFO]: 依赖包安装尝试 $pkg_attempt/3"
            if [ "$PACKAGE_MANAGER" = "opkg" ]; then
                # 先检查依赖是否已齐全: 已齐全时无需访问包源, 避免包源不可达阻断安装
                local deps_ready=true
                for pkg in $PACKAGES_TO_CHECK; do
                    opkg list-installed 2>/dev/null | grep -q "^$pkg " || { deps_ready=false; break; }
                done
                if $deps_ready; then
                    pkg_install_success=true
                    echo "[INFO]: 所有依赖包已安装, 跳过包源更新"
                    break
                fi

                echo "[INFO]: 更新opkg包列表..."
                opkg update || continue
                echo "[INFO]: 安装依赖包: $PACKAGES_TO_CHECK"
                opkg install $PACKAGES_TO_CHECK || continue

                local all_installed=true
                for pkg in $PACKAGES_TO_CHECK; do
                    opkg list-installed | grep -q "^$pkg " || { all_installed=false; break; }
                done

                if $all_installed; then
                    pkg_install_success=true
                    echo "[INFO]: 所有依赖包安装成功"
                    break
                fi
            elif [ "$PACKAGE_MANAGER" = "apk" ]; then
                # 先检查依赖是否已齐全: 已齐全时无需访问包源, 避免包源不可达阻断安装
                local deps_ready=true
                for pkg in $PACKAGES_TO_CHECK; do
                    apk info 2>/dev/null | grep -q "^$pkg$" || { deps_ready=false; break; }
                done
                if $deps_ready; then
                    pkg_install_success=true
                    echo "[INFO]: 所有依赖包已安装, 跳过包源更新"
                    break
                fi

                echo "[INFO]: 更新apk包列表..."
                apk update || continue
                echo "[INFO]: 安装依赖包: $PACKAGES_TO_CHECK"
                apk add --no-cache $PACKAGES_TO_CHECK || continue

                local all_installed=true
                for pkg in $PACKAGES_TO_CHECK; do
                    apk info | grep -q "^$pkg$" || { all_installed=false; break; }
                done

                if $all_installed; then
                    pkg_install_success=true
                    echo "[INFO]: 所有依赖包安装成功"
                    break
                fi
            fi
        done

        if ! $pkg_install_success; then
            echo "[WARNING]: 部分依赖包安装失败"
            echo "[WARNING]: 请手动安装: $PACKAGES_TO_CHECK"
            echo "[WARNING]: 缺少依赖可能导致 tailscale 运行异常"
        fi
    else
        echo "[WARNING]: 未检测到包管理器，请确保以下依赖已手动安装:"
        echo "[WARNING]:   $PACKAGES_TO_CHECK"
    fi

    # 修改 init.d 脚本中的二进制路径（如果与默认不同）
    local initd_path="${install_path}"
    if [ "$install_path" = "/usr/sbin" ] && [ -f "$TAILSCALE_MODE_MARKER" ]; then
        local marker_path
        marker_path=$(cat "$TAILSCALE_MODE_MARKER" 2>/dev/null | cut -d':' -f2)
        [ -n "$marker_path" ] && initd_path="$marker_path"
    fi
    if [ "$initd_path" != "/usr/sbin" ]; then
        echo "[INFO]: 更新init.d脚本中的二进制路径..."
        if [ -f "/etc/init.d/tailscale" ]; then
            sed -i "s|/usr/sbin/tailscaled|${initd_path}/tailscaled|g" "/etc/init.d/tailscale" 2>/dev/null || true
        fi
    fi

    echo "[INFO]: 设置文件权限..."
    chmod +x "/etc/init.d/tailscale" 2>/dev/null || true
    chmod +x "/usr/sbin/tailscale" 2>/dev/null || true
    chmod +x "/usr/sbin/tailscaled" 2>/dev/null || true

    echo "[INFO]: 二进制安装完成!"
    echo "[INFO]: 正在启动tailscale服务..."

    /etc/init.d/tailscale enable 2>/dev/null || true
    # 完整重启：更新场景下先停止旧进程再启动新二进制，
    # 避免对运行中的 daemon 执行 cleanup（清掉地址与防火墙规则）
    /etc/init.d/tailscale restart 2>/dev/null || /etc/init.d/tailscale start 2>/dev/null || true

    sleep 3

    if pidof tailscaled >/dev/null 2>&1; then
        echo "[INFO]: tailscale服务已启动"
        # 服务验证通过, 清理紧凑替换保留的回滚备份并解除取消 trap
        if [ -n "$BINARY_ROLLBACK_FILE" ] && [ -f "$BINARY_ROLLBACK_FILE" ]; then
            rm -f "$BINARY_ROLLBACK_FILE"
            BINARY_ROLLBACK_FILE=""
            BINARY_TIGHT_PATH=""
            trap - TERM INT
        fi
    else
        # 服务未能启动: 紧凑替换保留了回滚备份时恢复旧程序
        if [ -n "$BINARY_ROLLBACK_FILE" ] && [ -f "$BINARY_ROLLBACK_FILE" ]; then
            echo "[WARNING]: 新程序未能启动, 正在回滚旧程序..."
            # 清理可能被 procd 拉起的残留实例/进程, 并删除新文件释放空间,
            # 否则回滚副本可能因空间不足落盘失败
            ubus call service delete '{"name":"tailscale"}' 2>/dev/null || true
            for p in $(pidof tailscaled); do
                kill "$p" 2>/dev/null || true
            done
            sleep 1
            rm -f "$file_path"
            if cp "$BINARY_ROLLBACK_FILE" "${file_path}.new" 2>/dev/null \
                && [ "$(wc -c < "${file_path}.new" 2>/dev/null || echo 0)" = "$(wc -c < "$BINARY_ROLLBACK_FILE" 2>/dev/null || echo 1)" ] \
                && mv -f "${file_path}.new" "$file_path" 2>/dev/null; then
                chmod +x "$file_path" 2>/dev/null || true
                rm -f "$BINARY_ROLLBACK_FILE"
                BINARY_ROLLBACK_FILE=""
                /etc/init.d/tailscale restart 2>/dev/null || /etc/init.d/tailscale start 2>/dev/null || true
                sleep 3
                if pidof tailscaled >/dev/null 2>&1; then
                    echo "[INFO]: 已回滚旧程序, 服务恢复运行"
                else
                    echo "[WARNING]: 回滚后服务仍未启动, 请手动执行: /etc/init.d/tailscale restart"
                fi
            else
                rm -f "${file_path}.new"
                echo "[WARNING]: 回滚落盘失败, 请手动恢复: cp $BINARY_ROLLBACK_FILE $file_path"
            fi
        fi
        echo "[WARNING]: tailscale服务未能启动, 请手动执行: /etc/init.d/tailscale restart"
        exit 1
    fi

    sleep 2
    check_tailscale_install_status

    if [ "$TAILSCALE_INSTALL_STATUS" = "binary" ] && [ "$IS_TAILSCALE_INSTALLED" = "true" ]; then
        if [ "$silent_install" != "true" ]; then
            echo "[INFO]: tailscale服务启动完成"
            echo ""
            echo "┌─ Tailscale安装&服务启动完成!!!"
            echo "│"
            echo "│ 安装路径: ${install_path}"
            echo "│ 现在您可以按照您希望的方式开始使用!"
            echo "│ 直接启动: tailscale up"
            echo "│ 安装后有任何无法使用的问题, 可以于:"
            echo "│ ${REPO_URL}/issues"
            echo "│ 提出反馈. 谢谢您的使用! /<3"
            echo "└─"
            echo ""
            echo "[INFO]: 正在重新初始化脚本, 请稍候..."
            init "" "false"
        fi
    else
        echo "[ERROR]: 二进制安装失败，请检查安装日志"
        exit 1
    fi
}

# 函数：临时安装切换到二进制安装
temp_to_binary() {
    binary_install "true"
}

# 函数：持久安装切换到二进制安装
persistent_to_binary() {
    binary_install "true"
}

# 函数：二进制安装切换到持久安装
binary_to_persistent() {
    persistent_install "true"
}

# 函数：二进制安装切换到临时安装
binary_to_temp() {
    temp_install "true"
}

# ──────────────────────────────────────────────
# Cron 自动更新
# ──────────────────────────────────────────────

# 函数：更简单的版本号比较 (返回 0 表示有新版本)
version_gt() {
    test "$(echo "$@" | tr " " "\n" | sort -V | tail -n 1)" = "$1"
}

# 函数：cron 检测更新（被 cron 脚本调用）
cron_check_update() {
    local old_version="$TAILSCALE_LOCAL_VERSION"
    local new_version="$TAILSCALE_LATEST_VERSION"

    if [ -z "$old_version" ] || [ "$old_version" = "none" ]; then
        echo "[$(date)] TAILSCALE_CRON: 未检测到已安装版本, 跳过更新检查" >> "$CRON_LOG"
        return 0
    fi

    if [ -z "$new_version" ]; then
        echo "[$(date)] TAILSCALE_CRON: 无法获取远程版本, 可能网络不可达" >> "$CRON_LOG"
        return 0
    fi

    echo "[$(date)] TAILSCALE_CRON: 本地版本=$old_version, 远程版本=$new_version" >> "$CRON_LOG"

    if [ "$old_version" = "$new_version" ]; then
        echo "[$(date)] TAILSCALE_CRON: 已是最新版本, 无需更新" >> "$CRON_LOG"
        return 0
    fi

    if version_gt "$new_version" "$old_version"; then
        echo "[$(date)] TAILSCALE_CRON: 发现新版本 $new_version (当前 $old_version)" >> "$CRON_LOG"

        # 安全检测: 如果 tailscale 正在活跃使用, 跳过本次更新
        local active_peers=0
        # 仅统计真正 active 的对端（idle 不代表正在使用）；grep -c 计数为 0 时
        # 会输出 0 并返回非零, 加 || true 避免拼出 "0\n0" 畸形值
        active_peers=$(tailscale status 2>/dev/null | grep -cw 'active' || true)
        [ -z "$active_peers" ] && active_peers=0
        if [ "$active_peers" -gt 0 ] 2>/dev/null; then
            echo "[$(date)] TAILSCALE_CRON: 有 ${active_peers} 个活跃对端, 跳过更新以避免断网" >> "$CRON_LOG"
            return 0
        fi

        echo "[$(date)] TAILSCALE_CRON: 开始自动更新 (variant=$TAILSCALE_VARIANT)..." >> "$CRON_LOG"
        # cron 环境没有交互式 SSH 连接，无需后台守护
        export TS_NO_DAEMON=true
        # 根据当前安装模式自动选择更新方式
        local update_rc=0
        if [ "$TAILSCALE_VARIANT" = "full" ] && [ "$TAILSCALE_INSTALL_STATUS" != "persistent" ]; then
            echo "[$(date)] TAILSCALE_CRON: 错误 - full 变体仅支持持久安装，当前模式($TAILSCALE_INSTALL_STATUS)无法自动更新" >> "$CRON_LOG"
            return 1
        fi
        case "$TAILSCALE_INSTALL_STATUS" in
            temp)
                temp_install "" "true" >> "$CRON_LOG" 2>&1 || update_rc=$?
                ;;
            persistent)
                persistent_install "" "true" >> "$CRON_LOG" 2>&1 || update_rc=$?
                ;;
            binary)
                binary_install "" "true" >> "$CRON_LOG" 2>&1 || update_rc=$?
                ;;
        esac
        if [ "$update_rc" = "0" ]; then
            echo "[$(date)] TAILSCALE_CRON: 更新完成(模式=$TAILSCALE_INSTALL_STATUS, variant=$TAILSCALE_VARIANT)" >> "$CRON_LOG"
        else
            echo "[$(date)] TAILSCALE_CRON: 更新失败(rc=$update_rc, 模式=$TAILSCALE_INSTALL_STATUS, variant=$TAILSCALE_VARIANT)" >> "$CRON_LOG"
        fi
        return "$update_rc"
    fi
}

# 函数：生成 cron 检查脚本
generate_cron_script() {
    cat > "$CRON_SCRIPT" << 'CRONEOF'
#!/bin/sh
# Tailscale 自动更新检查脚本 - 由 install.sh 生成
# 此脚本被 crond 定时调用

# 获取脚本路径 (仅信任 root 专属路径; /tmp、/mnt 等世界可写目录中的
# 同名脚本可能被本地用户替换后由 root 通过 crond 执行)
SCRIPT_CANDIDATES="/usr/sbin/tailscale-install.sh /usr/sbin/install.sh"

for script in $SCRIPT_CANDIDATES; do
    if [ -f "$script" ]; then
        # 运行 cron-check (初始化 + 版本比较 + 自动更新)
        sh "$script" --cron-check
        exit $?
    fi
done

# 如果找不到受信任的 install.sh, 记录错误并退出
LOG="/var/log/tailscale-update.log"
echo "[$(date)] TAILSCALE_CRON: 错误 - 找不到 install.sh" >> "$LOG"
exit 1
CRONEOF
    chmod +x "$CRON_SCRIPT"
}

# 函数：设置 crontab
cron_setup() {
    local interval="${1:-daily}"
    local specific_hour=""
    local specific_min=""

    # 生成检查脚本
    generate_cron_script

    # 将当前脚本固化到 root 专属路径, 供 cron 使用:
    # 世界可写目录中的脚本可能被本地用户替换后由 root 执行
    if [ -f "$0" ] && cp "$0" /usr/sbin/tailscale-install.sh 2>/dev/null; then
        chmod 755 /usr/sbin/tailscale-install.sh 2>/dev/null || true
    fi

    # 解析时间参数
    local cron_time=""
    case "$interval" in
        hourly)    cron_time="0 * * * *" ;;
        daily)     cron_time="0 4 * * *" ;;
        weekly)    cron_time="0 4 * * 0" ;;
        monthly)   cron_time="0 4 1 * *" ;;
        *h)
            # 小时间隔, 如 6h -> 0 */6 * * * (不能写成 */360, 分钟字段无此语义)
            local hours="${interval%h}"
            if echo "$hours" | grep -q '^[0-9]\+$' && [ "$hours" -ge 1 ] && [ "$hours" -le 23 ] 2>/dev/null; then
                cron_time="0 */${hours} * * *"
            else
                echo "[WARNING]: 无效的小时间隔 '$interval', 使用默认 4:00"
                cron_time="0 4 * * *"
            fi
            ;;
        *min)
            # 分钟间隔, 如 30min -> */30 * * * *
            local mins="${interval%min}"
            if echo "$mins" | grep -q '^[0-9]\+$' && [ "$mins" -ge 1 ] && [ "$mins" -le 59 ] 2>/dev/null; then
                cron_time="*/${mins} * * * *"
            else
                echo "[WARNING]: 无效的分钟间隔 '$interval', 使用默认 4:00"
                cron_time="0 4 * * *"
            fi
            ;;
        *:*)
            # 支持 HH:MM 或 H:MM 格式（如 05:00 或 5:00）
            local hour="${interval%%:*}"
            local min="${interval##*:}"
            # 去除前导零 (兼容 BusyBox ash)
            hour="$(echo "$hour" | sed 's/^0*//')"
            min="$(echo "$min" | sed 's/^0*//')"
            [ -z "$hour" ] && hour="0"
            [ -z "$min" ] && min="0"
            if [ "$hour" -ge 0 ] && [ "$hour" -le 23 ] && [ "$min" -ge 0 ] && [ "$min" -le 59 ] 2>/dev/null; then
                cron_time="${min} ${hour} * * *"
                specific_hour="$hour"
                specific_min="$min"
                echo "[INFO]: 解析到具体时间: ${hour}:${min}"
            else
                echo "[WARNING]: 无效时间格式 '$interval', 使用默认 4:00"
                cron_time="0 4 * * *"
            fi
            ;;
        *)
            # 纯数字按分钟处理
            if echo "$interval" | grep -q '^[0-9]\+$' && [ "$interval" -ge 1 ] && [ "$interval" -le 59 ] 2>/dev/null; then
                cron_time="*/${interval} * * * *"
            else
                echo "[ERROR]: 未知间隔 '$interval', 使用 daily"
                cron_time="0 4 * * *"
            fi
            ;;
    esac

    # 写入 crontab
    # 注意：标记必须放在命令之后——BusyBox crond 将行内 '#' 之后视为注释，
    # 放在命令前会导致整条命令为空（cron 静默不执行）
    local cron_line="${cron_time} ${CRON_SCRIPT} >/dev/null 2>&1 ${CRON_ID}"

    # 检查是否已存在
    if grep -q "$CRON_ID" /etc/crontabs/root 2>/dev/null; then
        sed -i "/$CRON_ID/d" /etc/crontabs/root 2>/dev/null
        echo "[INFO]: 已移除旧的 cron 条目"
    fi

    echo "$cron_line" >> /etc/crontabs/root 2>/dev/null || {
        echo "[ERROR]: 无法写入 /etc/crontabs/root, 请检查权限"
        return 1
    }

    # 确保 crond 正在运行
    if ! pgrep crond >/dev/null 2>&1; then
        /etc/init.d/cron start 2>/dev/null || crond -b 2>/dev/null || true
    fi

    echo "[INFO]: cron 自动更新已设置 (间隔: $interval)"
    echo "[INFO]: 脚本: $CRON_SCRIPT"
    echo "[INFO]: 日志: $CRON_LOG"
    echo "[INFO]: 条目: $cron_line"
}

# 函数：移除 cron
cron_remove() {
    if grep -q "$CRON_ID" /etc/crontabs/root 2>/dev/null; then
        sed -i "/$CRON_ID/d" /etc/crontabs/root 2>/dev/null
        echo "[INFO]: cron 自动更新已移除"
    else
        echo "[INFO]: 未找到 cron 自动更新条目"
    fi
    rm -f "$CRON_SCRIPT" /usr/sbin/tailscale-install.sh 2>/dev/null || true
}

# 函数：显示 cron 状态
cron_status() {
    echo "╔═══════════════════ Cron 自动更新 ═══════════════════╗"
    if grep -q "$CRON_ID" /etc/crontabs/root 2>/dev/null; then
        local entry
        entry=$(grep "$CRON_ID" /etc/crontabs/root)
        echo "  状态: 已启用"
        echo "  条目: $entry"
        echo "  脚本: $CRON_SCRIPT"
        echo "  日志: $CRON_LOG"
        if [ -f "$CRON_LOG" ]; then
            echo "  最近日志:"
            tail -5 "$CRON_LOG" 2>/dev/null | sed 's/^/    /'
        fi
    else
        echo "  状态: 未设置"
    fi
    echo "  说明: cron 会用当前安装模式自动更新 tailecale"
    echo "╚══════════════════════════════════════════════════════╝"
}

# 函数：下载器
downloader() {
    local attempt_range="1 2 3"
    local attempt_timeout=20

    local sha_file="/tmp/$TAILSCALE_FILE.sha256"
    local target_file=""
    local file_path=""

    if [ "$PACKAGE_MANAGER" = "opkg" ]; then
        target_file="$TAILSCALE_FILE.ipk"
        file_path="/tmp/$TAILSCALE_FILE.ipk"
    elif [ "$PACKAGE_MANAGER" = "apk" ]; then
        target_file="$TAILSCALE_FILE.apk"
        file_path="/tmp/$TAILSCALE_FILE.apk"
    fi

    echo "[INFO]: 开始下载tailscale包文件: $target_file"

    for attempt_times in $attempt_range; do
        echo "[INFO]: 下载尝试 $attempt_times/3"
        if ! wget -cO "$file_path" "${AVAILABLE_URL_HEAD}/${DEVICE_TARGET}/$target_file"; then
            if [ "$attempt_times" == "3" ]; then
                echo "[ERROR]: $target_file 三次下载均失败，可能原因：网络连接异常或代理不可用"
                echo "[ERROR]: 请检查网络连接后重新运行本脚本"
                sleep 3
                rm -f "$file_path" "$sha_file"
                exit 1
            fi
            echo "[INFO]: 下载失败，准备重试..."
            continue
        fi

        echo "[INFO]: 下载校验文件..."
        if [ "$PACKAGE_MANAGER" = "opkg" ]; then
            wget -cO "$sha_file" --timeout="$attempt_timeout" "${AVAILABLE_URL_HEAD}/${DEVICE_TARGET}/ipk.sha256"
        elif [ "$PACKAGE_MANAGER" = "apk" ]; then
            wget -cO "$sha_file" --timeout="$attempt_timeout" "${AVAILABLE_URL_HEAD}/${DEVICE_TARGET}/apk.sha256"
        fi

        printf '%s' "$(cat "$sha_file" | tr -d '\n\r')" > "$sha_file"
        printf '  %s\n' "$file_path" >> "$sha_file"

        echo "[INFO]: 验证文件完整性..."
        if [ ! -s "$sha_file" ] || ! sha256sum -c "$sha_file" >/dev/null 2>&1; then
            if [ "$attempt_times" == "3" ]; then
                echo "[ERROR]: tailscale 文件三次下载均失败，可能原因：文件损坏或网络不稳定"
                echo "[ERROR]: 请检查网络后重新运行本脚本"
                sleep 3
                rm -f "$file_path" "$sha_file"
                exit 1
            else
                echo "[INFO]: tailscale 文件校验不通过，正在尝试重新下载..."
                rm -f "$file_path" "$sha_file"
                sleep 3
            fi
        else
            echo "[INFO]: tailscale 文件校验通过!"
            rm -f "$sha_file"
            break
        fi
    done
}

# 函数：tailscale服务停止器
tailscale_stoper() {
    echo ""
    echo "[INFO]: 停止tailscale服务..."
    if [ "$TAILSCALE_INSTALL_STATUS" = "temp" ]; then
        echo "[INFO]: 检测到临时安装模式"
        /etc/init.d/tailscale stop
        echo "[INFO]: 执行tailscale down..."
        /tmp/tailscale down --accept-risk=lose-ssh
        echo "[INFO]: 执行tailscale logout..."
        /tmp/tailscale logout
        echo "[INFO]: 禁用tailscale开机启动..."
        /etc/init.d/tailscale disable
    elif [ "$TAILSCALE_INSTALL_STATUS" = "persistent" ]; then
        echo "[INFO]: 检测到持久安装模式"
        /etc/init.d/tailscale stop
        echo "[INFO]: 执行tailscale down..."
        /usr/sbin/tailscale down --accept-risk=lose-ssh
        echo "[INFO]: 执行tailscale logout..."
        /usr/sbin/tailscale logout
        echo "[INFO]: 禁用tailscale开机启动..."
        /etc/init.d/tailscale disable
    elif [ "$TAILSCALE_INSTALL_STATUS" = "binary" ]; then
        echo "[INFO]: 检测到二进制安装模式"
        /etc/init.d/tailscale stop 2>/dev/null || true
        echo "[INFO]: 执行tailscale down..."
        /usr/sbin/tailscale down --accept-risk=lose-ssh 2>/dev/null || true
        echo "[INFO]: 执行tailscale logout..."
        /usr/sbin/tailscale logout 2>/dev/null || true
        echo "[INFO]: 禁用tailscale开机启动..."
        /etc/init.d/tailscale disable 2>/dev/null || true
    else
        echo "[INFO]: 未识别的安装状态, 尝试停止运行中的服务..."
        /etc/init.d/tailscale stop 2>/dev/null || true
        killall tailscaled 2>/dev/null || true
    fi
    echo "[INFO]: tailscale服务停止完成"
    echo ""
}

# 函数：初始化
init() {
    local show_init_progress_bar=$1
    local change_dns=$2

    local functions="check_package_manager check_device_target check_tailscale_install_status auto_select_installed_variant check_device_memory check_device_storage test_proxy get_tailscale_info"
    local function_count=8
    local total=$function_count
    local progress=0

    if [ "$show_init_progress_bar" != "false" ]; then

        if [ "$change_dns" != "false" ]; then
            #询问是否更改DNS
            read -n 1 -p "[WARNING]: 是否将系统DNS更改为(223.5.5.5,119.29.29.29)以提高解析速度? (y/N): " dns_choice
            if [ "$dns_choice" = "Y" ] || [ "$dns_choice" = "y" ]; then
                echo ""
                set_system_dns
                echo "[INFO]: 系统DNS已更改"
            fi
        fi

        echo ""

        printf "\r[INFO]初始化中: [%-50s] %3d%%" "$(printf '='%.0s $(seq 1 "$progress"))" "$((progress * 2))"

        for function in $functions; do
            eval "$function"
            progress=$((progress + 1))
            percent=$((progress * 100 / function_count))
            bars=$((percent / 2))
            printf "\r[INFO]初始化中: [%-50s] %3d%%" "$(printf '=%.0s' $(seq 1 "$bars"))" "$percent"
        done

        printf "\r[INFO]  完成  : [%-50s] %3d%%" "$(printf '='%.0s $(seq 1 "$bars"))" "$percent"
    else
        for function in $functions; do
            eval "$function"
        done
    fi
    echo ""
}

# 函数：退出
script_exit() {
    echo ""
    echo "┌─ THANKS!!!感谢您的信任与使用!!!"
    echo "│"
    echo "│ 如果该脚本对您有帮助, 您可以点一颗Star支持我!"
    echo "│ "$REPO_URL"/"
    echo "│ 安装后产生无法使用等情况, 您可以于:"
    echo "│ "$REPO_URL"/issues"
    echo "│ 提出反馈. 谢谢您的使用! /<3"
    echo "└─"
    exit 0
}


# 函数：显示基本信息
show_info() {
    echo "╔═════════════════════ 基 本 信 息 ═════════════════════╗"

    echo "   设备信息："
    echo "     - 当前设备TARGET：[${DEVICE_TARGET}]"
    echo "     - 可用 / 所有 存储空间：($DEVICE_STORAGE_AVAILABLE / $DEVICE_STORAGE_TOTAL) M"
    echo "     - 可用 / 所有 内存：($DEVICE_MEM_FREE / $DEVICE_MEM_TOTAL) M"
    echo "   "

    echo "   本地Tailscale信息："
    if [ "$IS_TAILSCALE_INSTALLED" = "true" ]; then
        echo "     - 安装状态: 已安装"
        if [ "$TAILSCALE_INSTALL_STATUS" = "temp" ]; then
            echo "     - 安装模式: 临时安装"
            echo "     - 二进制路径: /tmp"
        elif [ "$TAILSCALE_INSTALL_STATUS" = "persistent" ]; then
            echo "     - 安装模式: 持久安装"
            echo "     - 二进制路径: /usr/sbin"
        elif [ "$TAILSCALE_INSTALL_STATUS" = "binary" ]; then
            local binary_info_path="/usr/sbin"
            if [ -f "$TAILSCALE_MODE_MARKER" ]; then
                binary_info_path=$(cat "$TAILSCALE_MODE_MARKER" 2>/dev/null | cut -d':' -f2)
            fi
            echo "     - 安装模式: 二进制安装"
            echo "     - 二进制路径: ${binary_info_path}"
        fi
        echo "     - 版本: $TAILSCALE_LOCAL_VERSION"
        echo "     - 构建版本: ${TAILSCALE_LOCAL_VARIANT:-未知}"
    elif [ "$TAILSCALE_INSTALL_STATUS" = "unknown" ]; then
        echo "     - 安装状态: 异常"
        echo "     - 安装模式: 未知(存在tailscale文件, 但tailscale运行异常)"
        echo "     - 版本: 未知"
    else
        echo "     - 安装状态: 未安装"
        echo "     - 安装模式: 未安装"
        echo "     - 版本: 未安装"

    fi

    echo "   "
    echo "   最新Tailscale信息："
    echo "     - 目标版本: $TAILSCALE_VARIANT"
    echo "     - 版本: $TAILSCALE_LATEST_VERSION"
    if [ "$TAILSCALE_VARIANT" = "full" ]; then
        echo "     - 安装占用: 约 27-30 M (下载包 ~11 M)"
    else
        echo "     - 文件大小: $TAILSCALE_FILE_SIZE M"
    fi
    if [ "$IS_TAILSCALE_INSTALLED" = "true" ]; then
        if [ "$TAILSCALE_LATEST_VERSION" != "$TAILSCALE_LOCAL_VERSION" ]; then
            echo "     - 有新版本可用, 您可以选择更新"
        elif [ -n "$TAILSCALE_LOCAL_VARIANT" ] && [ "$TAILSCALE_LOCAL_VARIANT" != "$TAILSCALE_VARIANT" ]; then
            echo "     - 目标版本($TAILSCALE_VARIANT)与当前($TAILSCALE_LOCAL_VARIANT)不同, 可选择更新切换"
        else
            echo "     - 已是最新版本"
        fi
    fi

    echo "   "
    echo "   提示："
    if [ "$TAILSCALE_PERSISTENT_INSTALLABLE" = "true" ]; then
        echo "     - 持久安装：可用"
    else
        echo "     - 持久安装：不可用"
    fi
    if [ "$TAILSCALE_VARIANT" = "full" ]; then
        echo "     - 临时安装：不可用(Full仅提供安装包)"
        echo "     - 二进制安装：不可用(Full仅提供安装包)"
    else
        if [ "$TAILSCALE_TEMP_INSTALLABLE" = "true" ]; then
            echo "     - 临时安装：可用"
        else
            echo "     - 临时安装：不可用"
        fi
        if [ "$TAILSCALE_BINARY_INSTALLABLE" = "true" ] || [ -n "$PACKAGE_MANAGER" ]; then
            echo "     - 二进制安装：可用"
        else
            echo "     - 二进制安装：可用(需手动安装依赖)"
        fi
    fi
    if [ "$DEVICE_MEM_FREE" -lt 60 ]; then
        echo "     - 设备可用运行内存过低, Tailscale将：可能无法正常运行"
        if [ "$TAILSCALE_VARIANT" = "standard" ]; then
            echo "     - 建议：可切换至 tiny（低内存精简版）或 full（闪存充裕时）"
        fi
    elif [ "$DEVICE_MEM_FREE" -lt 120 ]; then
        echo "     - 设备可用运行内存较低, Tailscale将：可能运行卡顿"
    fi

    echo "   "
    echo "   代理："
    if [ "$USE_CUSTOM_PROXY" = "true" ]; then
        echo "     - GitHub代理: $AVAILABLE_URL_HEAD (自定义)"
    else
        echo "     - GitHub代理: $AVAILABLE_URL_HEAD (默认)"
    fi

    echo "╚═════════════════════ 基 本 信 息 ═════════════════════╝"
}


# Cron 菜单快捷函数
cron_setup_6h() {
    cron_setup "6h"
}
cron_setup_daily() {
    cron_setup "daily"
}
cron_setup_custom() {
    echo ""
    echo "┌─ 设置每日检查时间"
    echo "│"
    echo "│ 请输入具体时间 (24小时制, 格式 HH:MM)"
    echo "│ 例如: 05:00 (凌晨5点), 22:30 (晚上10点半)"
    echo "│ 留空则使用默认 04:00"
    echo "│"
    echo "│ 建议在非使用时段设置, 避免更新导致断网"
    echo "└─"
    echo ""
    read -p "时间 (HH:MM, 留空=04:00): " custom_time
    if [ -z "$custom_time" ]; then
        cron_setup "daily"
    else
        cron_setup "$custom_time"
    fi
}

# 菜单版二进制安装（带路径提示）
binary_install_menu() {
    echo ""
    echo "┌─ 二进制安装路径设置"
    echo "│"
    echo "│ 您可以指定安装路径（如 /mnt/sda1/tailscale）"
    echo "│ 留空则使用默认路径 /usr/sbin"
    echo "│"
    echo "└─"
    echo ""
    read -p "安装路径 (留空=默认): " input_path
    if [ -n "$input_path" ]; then
        # 转换为绝对路径
        input_path="${input_path%/}"
        if ! echo "$input_path" | grep -q "^/"; then
            input_path="$(cd "$(pwd)" 2>/dev/null; pwd)/${input_path}"
            echo "[INFO]: 转换为绝对路径: ${input_path}"
        fi
        CUSTOM_INSTALL_PATH="$input_path"
        BINARY_INSTALL_PATH="$input_path"
        echo "[INFO]: 使用自定义路径: $input_path"
    else
        CUSTOM_INSTALL_PATH=""
        echo "[INFO]: 使用默认路径: /usr/sbin"
    fi
    echo ""
    binary_install
}


# 函数：选择构建版本菜单
select_variant_menu() {
    echo ""
    echo "┌──────────────────── 选择构建版本 ────────────────────┐"
    echo "│ 当前目标版本: ${TAILSCALE_VARIANT}"
    echo "│   1). standard  默认标准版 (UPX, 安装 ~7.6M, 全功能)"
    echo "│   2). tiny      极限精简版 (UPX, 安装 ~4.7M, 仅核心路由, 低内存推荐)"
    echo "│   3). full      无压缩完整版 (No UPX, 安装 ~27-30M, 不可回收内存最低, 仅安装包)"
    echo "└──────────────────────────────────────────────────────┘"
    echo ""
    read -r -p "请选择版本 (1-3, 回车取消): " v_choice
    v_choice="$(trim_input "$v_choice")"
    local new_variant=""
    case "$v_choice" in
        1) new_variant="standard" ;;
        2) new_variant="tiny" ;;
        3) new_variant="full" ;;
        "")
            echo "[INFO]: 已取消切换构建版本"
            return 0
            ;;
        *)
            echo "[WARNING]: 无效选项 '$v_choice'"
            return 1
            ;;
    esac
    if [ "$new_variant" = "$TAILSCALE_VARIANT" ]; then
        echo "[INFO]: 当前已是 $TAILSCALE_VARIANT 版本"
        return 0
    fi
    local old_variant="$TAILSCALE_VARIANT"
    local old_explicit="$VARIANT_EXPLICIT"
    local old_url="$AVAILABLE_URL_HEAD"
    set_variant "$new_variant" || return 1
    if ! test_proxy "true"; then
        echo "[WARNING]: 目标版本 $new_variant 软件源暂不可达，已恢复为 $old_variant"
        set_variant "$old_variant"
        AVAILABLE_URL_HEAD="$old_url"
        VARIANT_EXPLICIT="$old_explicit"
        return 1
    fi
    VARIANT_EXPLICIT="true"
    echo "[INFO]: 已切换目标版本为: $TAILSCALE_VARIANT (${ACTIVE_REPO})"
    get_tailscale_info
    show_info
}

option_menu() {
    # 显示菜单并获取用户输入
    while true; do
        local menu_items=""
        local menu_operations=""
        local option_index=1

        menu_items="$option_index).显示基本信息"
        menu_operations="show_info"
        option_index=$((option_index + 1))

        menu_items="$menu_items $option_index).切换构建版本(当前:${TAILSCALE_VARIANT})"
        menu_operations="$menu_operations select_variant_menu"
        option_index=$((option_index + 1))

        if [ "$IS_TAILSCALE_INSTALLED" = "true" ]; then
            if [ "$TAILSCALE_VARIANT" = "full" ] && [ "$TAILSCALE_PERSISTENT_INSTALLABLE" != "true" ]; then
                :
            elif [ -n "$TAILSCALE_LOCAL_VARIANT" ] && [ "$TAILSCALE_LOCAL_VARIANT" != "$TAILSCALE_VARIANT" ]; then
                menu_items="$menu_items $option_index).更新/切换至${TAILSCALE_VARIANT}"
                menu_operations="$menu_operations update"
                option_index=$((option_index + 1))
            elif [ "$TAILSCALE_LATEST_VERSION" != "$TAILSCALE_LOCAL_VERSION" ]; then
                menu_items="$menu_items $option_index).更新"
                menu_operations="$menu_operations update"
                option_index=$((option_index + 1))
            fi
        fi

        if [ "$IS_TAILSCALE_INSTALLED" = "true" ]; then
            menu_items="$menu_items $option_index).卸载"
            menu_operations="$menu_operations remove"
            option_index=$((option_index + 1))
        fi

        if [ "$FOUND_TAILSCALE_FILE" = "true" ] && [ "$IS_TAILSCALE_INSTALLED" = "unknown" ]; then
            menu_items="$menu_items $option_index).删除残留文件(已找到tailscale文件但tailscale运行异常)"
            menu_operations="$menu_operations remove_unknown_file"
            option_index=$((option_index + 1))
        fi

        if [ "$TAILSCALE_INSTALL_STATUS" = "temp" ] && [ "$TAILSCALE_PERSISTENT_INSTALLABLE" = "true" ]; then
            menu_items="$menu_items $option_index).切换至持久安装"
            menu_operations="$menu_operations temp_to_persistent"
            option_index=$((option_index + 1))
        fi

        if [ "$IS_TAILSCALE_INSTALLED" = "false" ] && [ "$TAILSCALE_PERSISTENT_INSTALLABLE" = "true" ]; then
            menu_items="$menu_items $option_index).持久安装"
            menu_operations="$menu_operations persistent_install"
            option_index=$((option_index + 1))
        fi

        if [ "$TAILSCALE_INSTALL_STATUS" = "persistent" ] && [ "$TAILSCALE_VARIANT" != "full" ]; then
            menu_items="$menu_items $option_index).切换至临时安装"
            menu_operations="$menu_operations persistent_to_temp"
            option_index=$((option_index + 1))
        fi

        if [ "$IS_TAILSCALE_INSTALLED" = "false" ] && [ "$TAILSCALE_VARIANT" != "full" ]; then
            menu_items="$menu_items $option_index).临时安装"
            menu_operations="$menu_operations temp_install"
            option_index=$((option_index + 1))
        fi

        # 二进制安装选项
        if { [ "$TAILSCALE_INSTALL_STATUS" = "temp" ] || [ "$TAILSCALE_INSTALL_STATUS" = "persistent" ]; } && [ "$TAILSCALE_VARIANT" != "full" ]; then
            menu_items="$menu_items $option_index).切换至二进制安装"
            menu_operations="$menu_operations ${TAILSCALE_INSTALL_STATUS}_to_binary"
            option_index=$((option_index + 1))
        fi

        if [ "$IS_TAILSCALE_INSTALLED" = "false" ] && [ "$TAILSCALE_VARIANT" != "full" ]; then
            menu_items="$menu_items $option_index).二进制安装"
            menu_operations="$menu_operations binary_install_menu"
            option_index=$((option_index + 1))
        fi

        if [ "$TAILSCALE_INSTALL_STATUS" = "binary" ]; then
            if [ "$TAILSCALE_PERSISTENT_INSTALLABLE" = "true" ]; then
                menu_items="$menu_items $option_index).切换至持久安装"
                menu_operations="$menu_operations binary_to_persistent"
                option_index=$((option_index + 1))
            fi
            if [ "$TAILSCALE_VARIANT" != "full" ]; then
                menu_items="$menu_items $option_index).切换至临时安装"
                menu_operations="$menu_operations binary_to_temp"
                option_index=$((option_index + 1))
            fi
        fi

        # Cron 自动更新选项
        if [ "$IS_TAILSCALE_INSTALLED" = "true" ]; then
            if grep -q "$CRON_ID" /etc/crontabs/root 2>/dev/null; then
                menu_items="$menu_items $option_index).查看Cron状态"
                menu_operations="$menu_operations cron_status"
                option_index=$((option_index + 1))
                menu_items="$menu_items $option_index).移除Cron自动更新"
                menu_operations="$menu_operations cron_remove"
                option_index=$((option_index + 1))
            else
                menu_items="$menu_items $option_index).设置Cron自动更新(每6小时)"
                menu_operations="$menu_operations cron_setup_6h"
                option_index=$((option_index + 1))
                menu_items="$menu_items $option_index).设置Cron自动更新(每天)"
                menu_operations="$menu_operations cron_setup_daily"
                option_index=$((option_index + 1))
                menu_items="$menu_items $option_index).设置Cron自动更新(指定时间)"
                menu_operations="$menu_operations cron_setup_custom"
                option_index=$((option_index + 1))
            fi
        fi
        if [ "$IS_TAILSCALE_INSTALLED" != "true" ] || ! grep -q "$CRON_ID" /etc/crontabs/root 2>/dev/null; then
            :
        fi

        menu_items="$menu_items $option_index).退出"
        menu_operations="$menu_operations exit"

        echo ""
        echo "┌──────────────────────── 菜 单 ────────────────────────┐"

        # 遍历选项列表，动态生成菜单
        for item in $menu_items; do
            echo "│       $item"
        done
        echo ""

        read -r -p "│ 请输入选项(1 ~ $option_index): " choice
        choice="$(trim_input "$choice")"
        echo ""
        echo ""

        # 判断输入是否合法（先校验为纯数字, 避免空输入/字母触发 test 报错）
        if echo "$choice" | grep -q '^[0-9][0-9]*$' && [ "$choice" -ge 1 ] && [ "$choice" -le "$option_index" ]; then
            operation_index=1
            for operation in $menu_operations; do
                if [ "$operation_index" = "$choice" ]; then
                    eval "$operation"
                fi
                operation_index=$((operation_index + 1))
            done
            echo ""
        else
            echo "[WARNING]: 无效选项，请重试！"
            echo ""
            continue
        fi
    done
}

show_help() {
    echo "Tailscale on OpenWrt installer script. $SCRIPT_VERSION"
    echo "  Repo: $REPO_URL"
    echo ""
    echo "  Usage:   $0 [options]"
    echo ""
    echo "  Options:"
    echo "      --help                    Show this help"
    echo "      --yes                     Skip all confirmation prompts"
    echo ""
    echo "  Install modes (mutually exclusive, pick one):"
    echo "      --persistent-install      Install via opkg/apk package manager"
    echo "      --temp-install            Install to /tmp (volatile)"
    echo "      --bin-install [path]      Install as binary directly (optional path)"
    echo "      --mode persistent|temp|binary [path]"
    echo "                                Unified mode selector"
    echo ""
    echo "  Install options:"
    echo "      --variant <standard|tiny|full>"
    echo "                                Build variant (default: standard; full is persistent-only)"
    echo "      --install-path <path>     Custom install path for binary mode"
    echo "      --custom-proxy            Use a custom GitHub proxy"
    echo ""
    echo "  Other actions:"
    echo "      --uninstall               Uninstall tailscale (use with --yes)"
    echo "      --update                  Update tailscale (use with --yes)"
    echo "      --cron-setup [interval]   Setup auto-update cron (hourly/daily/weekly/monthly, HH:MM, Nmin, Nh)"
    echo "      --cron-remove             Remove auto-update cron"
    echo "      --cron-check              Check for update and install (called by cron)"
    echo "      --download-only           Only download/restore temp files (internal, boot wrapper)"
    echo ""
    echo "  Examples:"
    echo "      $0 --bin-install                          # Binary mode, default path"
    echo "      $0 --bin-install /mnt/usb                  # Binary mode, USB path"
    echo "      $0 --mode binary /mnt/usb --yes            # Same, no confirmations"
    echo "      $0 --persistent-install --yes               # Silent persistent install"
    echo "      $0 --variant tiny --persistent-install --yes  # Silent tiny variant install"
    echo "      $0 --variant full --persistent-install --yes  # Silent full variant install"
    echo "      $0 --uninstall --yes                        # Silent uninstall"
    echo "      $0 --temp-install                           # Temp install"
    echo "      $0 --cron-setup daily                       # Check daily at 4am"
    echo "      $0 --cron-setup 05:00                       # Check daily at 5:00"
    echo "      $0 --cron-setup 22:30                       # Check daily at 22:30"
    echo "      $0 --cron-setup hourly                      # Check every hour"
    echo "      $0 --cron-setup 30                          # Check every 30 minutes"
    echo "      $0 --cron-remove                            # Remove cron job"
}


# Unit tests source this file with INSTALL_SH_TESTING=1 to access helpers.
if [ "${INSTALL_SH_TESTING:-0}" = "1" ]; then
    return 0 2>/dev/null || exit 0
fi

# 读取参数
BIN_INSTALL="false"
DOWNLOAD_ONLY="false"
PERSISTENT_INSTALL="false"
UPDATE_MODE="false"
UNINSTALL_MODE="false"
CRON_CHECK="false"
CRON_SETUP="false"
CRON_REMOVE="false"
CRON_SETUP_INTERVAL="daily"
prev_arg=""
for arg in "$@"; do
    if [ "$prev_arg" = "--variant" ]; then
        case "$arg" in
            ''|-*)
                echo "[ERROR]: --variant requires a value (standard, tiny, or full)" >&2
                exit 1
                ;;
        esac
        set_variant "$arg" || exit 1
        VARIANT_EXPLICIT="true"
        prev_arg=""
        continue
    fi
    case $arg in
    --help)
        show_help
        exit 0
        ;;
    --yes|-y)
        YES_MODE="true"
        ;;
    --tempinstall|--temp-install)
        TMP_INSTALL="true"
        ;;
    --download-only)
        DOWNLOAD_ONLY="true"
        ;;
    --persistent-install)
        PERSISTENT_INSTALL="true"
        ;;
    --bin-install)
        BIN_INSTALL="true"
        ;;
    --install-path)
        # 此参数在后续循环中处理
        ;;
    --variant)
        next_is_path=false
        ;;
    --variant=*)
        set_variant "${arg#--variant=}" || exit 1
        VARIANT_EXPLICIT="true"
        next_is_path=false
        ;;
    --mode)
        # 此参数在后续循环中处理
        ;;
    --uninstall)
        UNINSTALL_MODE="true"
        ;;
    --update)
        UPDATE_MODE="true"
        ;;
    --cron-check)
        CRON_CHECK="true"
        ;;
    --cron-setup)
        CRON_SETUP="true"
        ;;
    --cron-remove)
        CRON_REMOVE="true"
        ;;
    --custom-proxy)
        if [ ! -t 0 ]; then
            echo "[ERROR]: --custom-proxy requires an interactive terminal" >&2
            exit 1
        fi
        while true; do
            echo "╔═══════════════════════════════════════════════════════╗"
            echo "║ [WARNING]!!!请您确认以下信息:                         ║"
            echo "║                                                       ║"
            echo "║ 您正在自定义GitHub代理, 请您确保您的代理有效, 否则脚  ║"
            echo "║ 本将无法正常运行, 确保格式如下:                       ║"
            echo "║ https://example.com                                   ║"
            echo "║                                                       ║"
            echo "║ 如果您有可用代理, 您可以提出issues, 我会将该代理加入  ║"
            echo "║ 脚本, 这将帮助大家, 谢谢!!!                           ║"
            echo "║ "$REPO_URL"/issues  ║"
            echo "║                                                       ║"
            echo "╚═══════════════════════════════════════════════════════╝"
            read -r -p "请输入您想要使用的代理并按回车: " custom_proxy
            while true; do
                echo "[INFO]: 您自定义的代理是: $custom_proxy"
                read -n 1 -p "您确定使用该代理吗? (y/N): " choise
                if [ "$choise" == "y" ] || [ "$choise" == "Y" ]; then
                    CUSTOM_PROXY_BASE="${custom_proxy%/}"
                    USE_CUSTOM_PROXY="true"
                    set_variant "$TAILSCALE_VARIANT"
                    break 2
                else
                    break
                fi
            done
        done
        ;;
    *)
        # 检查是否为 --install-path / --mode 或 --bin-install 的参数值
        if [ "$prev_arg" = "--install-path" ]; then
            CUSTOM_INSTALL_PATH="$arg"
            BINARY_INSTALL_PATH="$arg"
        elif [ "$prev_arg" = "--mode" ]; then
            # --mode persistent|temp|binary [path]
            case "$arg" in
                persistent) PERSISTENT_INSTALL="true" ;;
                temp|tmp)   TMP_INSTALL="true" ;;
                binary)     BIN_INSTALL="true" ;;
                *)
                    echo "[ERROR]: Invalid mode '$arg'. Use: persistent, temp, or binary"
                    exit 1
                    ;;
            esac
            # 下一个参数可能是路径
            next_is_path=true
        elif [ "$prev_arg" = "--bin-install" ]; then
            # --bin-install 可接受可选路径参数
            CUSTOM_INSTALL_PATH="$arg"
            BINARY_INSTALL_PATH="$arg"
            BIN_INSTALL="true"
        elif [ "$prev_arg" = "--mode" ] || [ "$next_is_path" = "true" ]; then
            # --mode persistent/temp/binary 后的可选路径
            if [ -n "$arg" ] && ! echo "$arg" | grep -q "^-"; then
                CUSTOM_INSTALL_PATH="$arg"
                BINARY_INSTALL_PATH="$arg"
            fi
            next_is_path=false
        elif [ "$prev_arg" = "--cron-setup" ]; then
            CRON_SETUP_INTERVAL="$arg"
        else
            echo "[ERROR]: Unknown argument: $arg"
            show_help
            exit 1
        fi
        ;;
    esac
    prev_arg="$arg"
done

# 主程序

main() {
    clear
    script_info
    init
    sleep 1
    clear
    script_info
    option_menu
}

if [ "$prev_arg" = "--install-path" ]; then
    echo "[ERROR]: --install-path requires a path" >&2
    exit 1
fi

if [ "$prev_arg" = "--variant" ]; then
    echo "[ERROR]: --variant requires a value (standard, tiny, or full)" >&2
    exit 1
fi

if [ "$TAILSCALE_VARIANT" = "full" ] && { [ "$TMP_INSTALL" = "true" ] || [ "$BIN_INSTALL" = "true" ] || [ "$DOWNLOAD_ONLY" = "true" ]; }; then
    echo "[ERROR]: full 变体仅提供 .ipk/.apk 安装包，不支持 --temp-install / --bin-install / --download-only；请改用 --persistent-install 或指定 --variant standard / tiny" >&2
    exit 1
fi

# 安装模式互斥检查
_mode_count=0
[ "$TMP_INSTALL" = "true" ] && _mode_count=$((_mode_count + 1))
[ "$PERSISTENT_INSTALL" = "true" ] && _mode_count=$((_mode_count + 1))
[ "$BIN_INSTALL" = "true" ] && _mode_count=$((_mode_count + 1))
if [ "$_mode_count" -gt 1 ]; then
    echo "[ERROR]: 安装模式互斥, 请只指定一种: --temp-install / --persistent-install / --bin-install"
    exit 1
fi

if [ "$DOWNLOAD_ONLY" = "true" ]; then
    check_package_manager
    check_device_target
    check_tailscale_install_status
    auto_select_installed_variant
    test_proxy
    get_tailscale_info
    temp_download_only
    exit $?
fi

if [ "$TMP_INSTALL" = "true" ]; then
    check_package_manager
    check_device_target
    check_tailscale_install_status
    auto_select_installed_variant
    test_proxy
    get_tailscale_info
    if [ "$TAILSCALE_INSTALL_STATUS" = "persistent" ] || [ "$TAILSCALE_INSTALL_STATUS" = "binary" ]; then
        # 与菜单切换行为一致: 从其他模式转来时执行转换清理
        temp_install "true" "true"
    else
        temp_install "" "true"
    fi
    exit $?
fi

if [ "$PERSISTENT_INSTALL" = "true" ]; then
    check_package_manager
    check_device_target
    check_tailscale_install_status
    auto_select_installed_variant
    test_proxy
    get_tailscale_info
    if [ "$TAILSCALE_INSTALL_STATUS" = "temp" ] || [ "$TAILSCALE_INSTALL_STATUS" = "binary" ]; then
        # 与菜单切换行为一致: 从其他模式转来时执行转换清理
        persistent_install "true" "true"
    else
        persistent_install "" "true"
    fi
    exit $?
fi

if [ "$BIN_INSTALL" = "true" ]; then
    check_package_manager
    check_device_target
    check_tailscale_install_status
    auto_select_installed_variant
    test_proxy
    get_tailscale_info
    if [ "$TAILSCALE_INSTALL_STATUS" = "persistent" ] || [ "$TAILSCALE_INSTALL_STATUS" = "temp" ]; then
        # 与菜单切换行为一致: 从其他模式转来时执行转换清理
        binary_install "true" "true"
    else
        binary_install "" "true"
    fi
    exit $?
fi

if [ "$UPDATE_MODE" = "true" ]; then
    check_package_manager
    check_device_target
    check_tailscale_install_status
    auto_select_installed_variant
    test_proxy
    get_tailscale_info
    update
    exit $?
fi

if [ "$UNINSTALL_MODE" = "true" ]; then
    check_package_manager
    check_device_target
    check_tailscale_install_status
    if [ "$IS_TAILSCALE_INSTALLED" = "true" ]; then
        remove
    else
        echo "[INFO]: Tailscale 未安装, 无需卸载"
    fi
    exit 0
fi

if [ "$CRON_CHECK" = "true" ]; then
    check_package_manager
    check_device_target
    check_tailscale_install_status
    auto_select_installed_variant
    test_proxy
    get_tailscale_info
    cron_check_update
    exit $?
fi

if [ "$CRON_SETUP" = "true" ]; then
    cron_setup "$CRON_SETUP_INTERVAL"
    exit $?
fi

if [ "$CRON_REMOVE" = "true" ]; then
    cron_remove
    exit 0
fi

main
