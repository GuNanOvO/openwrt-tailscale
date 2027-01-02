#!/bin/sh

# Script Information
SCRIPT_VERSION="v1.2.0"
SCRIPT_DATE="2026/12/29"

# Basic Configuration
REPO="gunanovo/openwrt-tailscale"
REPO_TINY="${REPO}-tiny"
REPO_FULL="${REPO}-full"
ACTIVE_REPO="${REPO}"
TAILSCALE_VARIANT="standard"
TAILSCALE_LOCAL_VARIANT=""
VARIANT_EXPLICIT="false"
TAILSCALE_VARIANT_MARKER="/usr/sbin/.tailscale_variant"
REPO_URL="https://github.com/${REPO}"
TAILSCALE_URL="https://raw.githubusercontent.com/${ACTIVE_REPO}/refs/heads/feed"
TAILSCALE_FILE="" # Set by get_tailscale_info
PACKAGES_TO_CHECK="libc kmod-tun ca-bundle"

# TMP Installation [/usr/sbin/tailscale]
TMP_TAILSCALE='#!/bin/sh
                set -e

                if [ -f "/tmp/tailscale" ]; then
                    /tmp/tailscale "$@"
                fi'

TAILSCALE_LATEST_VERSION="" # Set by get_tailscale_info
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
TAILSCALE_FILE_SIZE="" # Set by get_tailscale_info

TAILSCALE_PERSISTENT_INSTALLABLE=""
TAILSCALE_TEMP_INSTALLABLE=""
TAILSCALE_BINARY_INSTALLABLE=""

# Binary install path [default: /usr/sbin]
BINARY_INSTALL_PATH="/usr/sbin"
# Custom install path (set by --install-path)
CUSTOM_INSTALL_PATH=""
# Install mode marker file
TAILSCALE_MODE_MARKER="/usr/sbin/.tailscale_install_mode"

# Non-interactive mode (skip confirmation prompts)
YES_MODE="false"

# Cron auto-update
CRON_SCRIPT="/usr/sbin/tailscale-update-check"
CRON_ID="# tailscale-auto-update"
CRON_LOG="/var/log/tailscale-update.log"

ENABLE_INIT_PROGRESS_BAR="true"


# Function: Script Information
script_info() {
    echo "#╔╦╗┌─┐ ┬ ┬  ┌─┐┌─┐┌─┐┬  ┌─┐  ┌─┐┌┐┌  ╔═╗┌─┐┌─┐┌┐┌ ╦ ╦ ┬─┐┌┬┐  ╦ ┌┐┌┌─┐┌┬┐┌─┐┬  ┬  ┌─┐┬─┐#"
    echo "# ║ ├─┤ │ │  └─┐│  ├─┤│  ├┤   │ ││││  ║ ║├─┘├┤ │││ ║║║ ├┬┘ │   ║ │││└─┐ │ ├─┤│  │  ├┤ ├┬┘#"
    echo "# ╩ ┴ ┴ ┴ ┴─┘└─┘└─┘┴ ┴┴─┘└─┘  └─┘┘└┘  ╚═╝┴  └─┘┘└┘ ╚╩╝ ┴└─ ┴   ╩ ┘└┘└─┘ ┴ ┴ ┴┴─┘┴─┘└─┘┴└─#"
    echo "┌────────────────────────────────────────────────────────────────────────────────────────┐"
    echo "│ A script for installing Tailscale on OpenWrt, updating Tailscale, or...                │"
    echo "│ Project URL: $REPO_URL                             │"
    echo "│ Script Version: $SCRIPT_VERSION                                                                 │"
    echo "│ Update Date: $SCRIPT_DATE                                                                │"
    echo "│ Thank you for using, if it helps, please give a star /<3                               │"
    echo "└────────────────────────────────────────────────────────────────────────────────────────┘"
}

# Function: Switch build variant (standard / tiny / full)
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
            echo "[ERROR]: Invalid build variant '$variant'. Use: standard, tiny, or full" >&2
            return 1
            ;;
    esac

    TAILSCALE_URL="https://raw.githubusercontent.com/${ACTIVE_REPO}/refs/heads/feed"
    return 0
}

# Function: Trim whitespace from user input (works with OpenWrt BusyBox tr
# builds that omit POSIX character classes)
trim_input() {
    printf '%s' "$1" | tr -d ' \r\n\t'
}

# Function: Auto-select installed variant unless --variant was explicitly passed
auto_select_installed_variant() {
    if [ "$VARIANT_EXPLICIT" != "true" ] && [ -n "$TAILSCALE_LOCAL_VARIANT" ]; then
        set_variant "$TAILSCALE_LOCAL_VARIANT"
    fi
}

# Function: Keep cron helper copy in sync when upgrading via newer install script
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

# Function: Check Package Manager
check_package_manager() {
    if command -v opkg >/dev/null 2>&1; then
        PACKAGE_MANAGER="opkg"
    elif command -v apk >/dev/null 2>&1; then
        PACKAGE_MANAGER="apk"
    else
        PACKAGE_MANAGER=""
        echo "[WARNING]: No package manager (opkg/apk) found"
        echo "[WARNING]: Cannot determine the device architecture, all install modes are unavailable"
        echo "[WARNING]: Please install opkg or apk and retry"
    fi
}

# Function: Remove package-manager config/init backup files (tailscale-opkg, *.apk-new, etc.)
cleanup_package_backups() {
    rm -f /etc/config/tailscale-opkg /etc/config/tailscale.apk-new /etc/config/tailscale.opkg-new \
        /etc/init.d/tailscale.apk-new /etc/init.d/tailscale.opkg-new 2>/dev/null || true
}

# Function: drop the tailscale entry from the package manager (mode conversion).
# Removing files but keeping the DB entry makes a same-version reinstall a
# no-op with no binaries; the config is backed up and restored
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

# Function: Get Device Architecture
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
        echo "[ERROR]: Unable to get device architecture (requires opkg/apk), script exiting."
        exit 1
    fi

    raw_target="$(printf '%s' "$raw_target" \
        | tr -d '\r\n\t\\ ' )"

    if printf '%s' "$raw_target" | grep -qiE "$exclude_target"; then
        echo "[ERROR]: Current architecture [$raw_target] is not supported, script exiting."
        exit 1
    fi

    DEVICE_TARGET="$raw_target"
}

# Function: Detect Tailscale Installation Status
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

    # Flexible Status Judgment
    if $has_tmp; then
        if $bin_is_script; then
            # Core scenario: binary in tmp, usr has boot script
            TAILSCALE_INSTALL_STATUS="temp"
            IS_TAILSCALE_INSTALLED="true"
        elif $has_bin || $has_sbin; then
            # Conflict scenario: tmp has, usr also has real binary
            TAILSCALE_INSTALL_STATUS="unknown"
            IS_TAILSCALE_INSTALLED="true"
        else
            # Pure temporary scenario: only tmp has
            TAILSCALE_INSTALL_STATUS="temp"
            IS_TAILSCALE_INSTALLED="true"
        fi
    elif $has_bin || $has_sbin; then
        if $bin_is_symlink; then
            # Symlink → binary install mode (binary at custom path)
            TAILSCALE_INSTALL_STATUS="binary"
            IS_TAILSCALE_INSTALLED="true"
        elif $bin_is_script; then
            # Check if it's temp install script or binary install script
            if grep -q "/tmp/tailscaled" "$bin_sbin" 2>/dev/null || grep -q "/tmp/tailscaled" "$bin_bin" 2>/dev/null; then
                TAILSCALE_INSTALL_STATUS="temp"
                IS_TAILSCALE_INSTALLED="true"
            else
                TAILSCALE_INSTALL_STATUS="binary"
                IS_TAILSCALE_INSTALLED="true"
            fi
        else
            # Persistent scenario: real binary in usr/sbin
            TAILSCALE_INSTALL_STATUS="persistent"
            IS_TAILSCALE_INSTALLED="true"
        fi
    else
        IS_TAILSCALE_INSTALLED="false"
    fi

    # Marker file override (handles install path = /usr/sbin case)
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

# Function: Check Device Memory
check_device_memory() {
    local mem_info=$(free 2>/dev/null | grep "Mem:")
    local mem_total_kb=$(echo "$mem_info" | awk '{print $2}')
    local mem_available_kb=$(echo "$mem_info" | awk '{print $7}')

    [ -z "$mem_available_kb" ] && mem_available_kb=$(echo "$mem_info" | awk '{print $4}')

    if [ -z "$mem_total_kb" ] || ! echo "$mem_total_kb" | grep -q '^[0-9]\+$'; then
        echo "[ERROR]: Unable to identify total device memory value" && exit 1
    fi

    if [ -z "$mem_available_kb" ] || ! echo "$mem_available_kb" | grep -q '^[0-9]\+$'; then
        echo "[ERROR]: Unable to identify available device memory value" && exit 1
    fi

    DEVICE_MEM_TOTAL=$((mem_total_kb / 1024))
    DEVICE_MEM_FREE=$((mem_available_kb / 1024))
}

# Function: Check Device Storage Space
check_device_storage() {
    local mount_point="${1:-/}"

    local storage_info=$(df -Pk "$mount_point")
    local storage_used_kb=$(echo "$storage_info" | awk 'NR==2 {print $(NF-3)}')
    local storage_available_kb=$(echo "$storage_info" | awk 'NR==2 {print $(NF-2)}')

    if [ -z "$storage_used_kb" ] || ! echo "$storage_used_kb" | grep -q '^[0-9]\+$'; then
        echo "[ERROR]: Unable to identify used storage space value for $mount_point" && exit 1
    fi

    if ! echo "$storage_available_kb" | grep -q '^[0-9]\+$'; then
        echo "[ERROR]: Unable to identify available storage space value for $mount_point" && exit 1
    fi

    DEVICE_STORAGE_TOTAL=$(( (storage_used_kb + storage_available_kb) / 1024 ))
    DEVICE_STORAGE_AVAILABLE=$((storage_available_kb / 1024))
}

# Function: Get Tailscale Information
get_tailscale_info() {
    local version
    local file_size
    # Argument-driven paths (e.g. --persistent-install) may not have run the
    # device checks; make sure the dependencies are populated so the arithmetic
    # comparisons below never see empty values ("out of range")
    if [ -z "$DEVICE_MEM_FREE" ]; then
        check_device_memory
    fi
    if [ -z "$DEVICE_STORAGE_AVAILABLE" ]; then
        check_device_storage
    fi
    # Try 3 times
    local attempt_range="1 2 3"
    # Timeout (seconds)
    local attempt_timeout=10

    for attempt_times in $attempt_range; do
        version=$(wget -qO- --timeout=$attempt_timeout "${TAILSCALE_URL}/${DEVICE_TARGET}/version" | tr -d ' \n\r')
        if [ "$TAILSCALE_VARIANT" = "full" ]; then
            if [ -n "$version" ]; then
                break
            else
                sleep 1
            fi
        else
            file_size=$(wget -qO- --timeout=$attempt_timeout "${TAILSCALE_URL}/${DEVICE_TARGET}/bin.size" | tr -d ' \n\r')
            if [ -n "$version" ] && [ -n "$file_size" ]; then
                break
            else
                sleep 1
            fi
        fi
    done

    if [ -z "$version" ] || { [ "$TAILSCALE_VARIANT" != "full" ] && [ -z "$file_size" ]; }; then
        echo ""
        echo "[ERROR]: Unable to get tailscale version or file size"
        echo "1. Ensure network connection is normal"
        echo "2. Retry"
        echo "3. Report to developer"
        exit 1
    fi

    # Validate version/size format: HTML from a proxy/portal would otherwise
    # break the arithmetic or the download URL, so reject it early
    case "$version" in
        ''|*[!0-9A-Za-z.-]*)
            echo "[ERROR]: Invalid version received: $version"
            echo "[ERROR]: Please check network or proxy settings and retry"
            exit 1
            ;;
    esac
    if [ "$TAILSCALE_VARIANT" != "full" ]; then
        case "$file_size" in
            ''|*[!0-9]*)
                echo "[ERROR]: Invalid file size received: $file_size"
                echo "[ERROR]: Please check network or proxy settings and retry"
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
        # full variant hosts .ipk/.apk only (~27-30MB unpacked), no raw tailscaled binary
        # Count existing /usr/sbin/tailscaled when upgrading persistent install in place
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

    # Binary install feasibility: check available space on target path partition
    local binary_path_check="${CUSTOM_INSTALL_PATH:-/usr/sbin}"
    local binary_mount_point="/"
    # Try to get the mount point of the binary install path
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

# Function: Update
update() {
    echo "[INFO]: Updating (target variant: $TAILSCALE_VARIANT)..."
    if [ "$TAILSCALE_VARIANT" = "full" ] && [ "$TAILSCALE_INSTALL_STATUS" != "persistent" ]; then
        if [ "$TAILSCALE_PERSISTENT_INSTALLABLE" = "true" ]; then
            echo "[INFO]: Full variant supports persistent install only; switching to persistent installation..."
            persistent_install "true" "true" || return $?
        else
            echo "[ERROR]: Full variant is package-only (.ipk/.apk) and free storage is insufficient (> 30M required)" >&2
            return 1
        fi
    elif [ "$TAILSCALE_INSTALL_STATUS" = "temp" ]; then
        echo "[INFO]: Detected temporary installation mode, executing temporary installation update..."
        temp_install "" "true" || return $?
    elif [ "$TAILSCALE_INSTALL_STATUS" = "persistent" ]; then
        echo "[INFO]: Detected persistent installation mode, executing persistent installation update..."
        persistent_install "" "true" || return $?
    elif [ "$TAILSCALE_INSTALL_STATUS" = "binary" ]; then
        echo "[INFO]: Detected binary installation mode, executing binary installation update..."
        binary_install "" "true" || return $?
    fi

    # Skip restart confirmation if --yes mode
    if [ "$YES_MODE" = "true" ]; then
        # The install already restarted the service as needed; do not restart twice
        echo "[INFO]: --yes mode: service restart already handled by the install"
        init "" "false"
        return
    fi

    while true; do
        echo ""
        echo "┌─ [WARNING]!!! Please confirm the following:"
        echo "│"
        echo "│ You are updating Tailscale, Tailscale needs restart."
        echo "│ If you are currently connected to the device via"
        echo "│ Tailscale, you may lose connection. Please confirm"
        echo "│ your operation to avoid loss! Thank you for using!"
        echo "└─"
        echo ""

        read -n 1 -p "Confirm restart tailscale? (y/N): " choice

        if [ "$choice" = "Y" ] || [ "$choice" = "y" ]; then
            echo "[INFO]: Stopping tailscale service..."
            /etc/init.d/tailscale stop
            echo "[INFO]: Starting tailscale service..."
            /etc/init.d/tailscale start
            echo "[INFO]: Tailscale service restart complete"
            break
        else
            echo "[INFO]: Cancel restart tailscale, you can restart tailscale service later with command: /etc/init.d/tailscale stop && /etc/init.d/tailscale start"
            break
        fi
    done

    init "" "false"
}

# Function: Uninstall
remove() {
    if [ "$YES_MODE" != "true" ]; then
        while true; do
            echo "┌─ [WARNING]!!! Please confirm the following:"
            echo "│"
            echo "│ You are uninstalling Tailscale. After uninstallation,"
            echo "│ all your services relying on Tailscale will fail. If"
            echo "│ you are currently connected to the device via"
            echo "│ Tailscale, you may lose connection. Please confirm"
            echo "│ your operation to avoid loss! Thank you for using!"
            echo "└─"
            echo ""

            read -n 1 -p "Confirm uninstall tailscale? (y/N): " choice

            if [ "$choice" = "Y" ] || [ "$choice" = "y" ]; then
                break
            else
                echo "[INFO]: Cancel uninstall"
                return
            fi
        done
    fi
    echo "[INFO]: Starting uninstall..."
    tailscale_stoper

    if [ "$TAILSCALE_INSTALL_STATUS" = "persistent" ]; then
        echo "[INFO]: Removing persistent installation tailscale package..."
        if [ "$PACKAGE_MANAGER" = "opkg" ]; then
            opkg remove tailscale
            echo "[INFO]: opkg package removal complete"
        elif [ "$PACKAGE_MANAGER" = "apk" ]; then
            apk del tailscale
            echo "[INFO]: apk package removal complete"
        fi
    fi

    # If the package manager still lists tailscale, the removal was blocked by a
    # dependency (e.g. luci-app-tailscale-community); deleting the files would
    # break that package, so abort the uninstall and restore the service
    if [ "$PACKAGE_MANAGER" = "apk" ] && apk info 2>/dev/null | grep -q "^tailscale$"; then
        echo "[ERROR]: tailscale is still registered (a package may depend on it), uninstall aborted"
        echo "[ERROR]: Remove packages depending on tailscale (e.g. luci-app-tailscale-community) first"
        /etc/init.d/tailscale start 2>/dev/null || true
        exit 1
    fi
    if [ "$PACKAGE_MANAGER" = "opkg" ] && opkg list-installed 2>/dev/null | grep -q "^tailscale "; then
        echo "[ERROR]: tailscale is still registered (a package may depend on it), uninstall aborted"
        echo "[ERROR]: Remove packages depending on tailscale (e.g. luci-app-tailscale-community) first"
        /etc/init.d/tailscale start 2>/dev/null || true
        exit 1
    fi

    # Remove cron integration created by this script, but keep the
    # user-managed installer at /usr/sbin/install.sh
    if grep -q "$CRON_ID" /etc/crontabs/root 2>/dev/null \
        || [ -e "$CRON_SCRIPT" ] || [ -e "/usr/sbin/tailscale-install.sh" ]; then
        cron_remove
    fi

    # Clean up binary installation path files if in binary mode
    if [ "$TAILSCALE_INSTALL_STATUS" = "binary" ]; then
        local binary_path=""
        if [ -f "$TAILSCALE_MODE_MARKER" ]; then
            binary_path=$(cat "$TAILSCALE_MODE_MARKER" 2>/dev/null | cut -d':' -f2)
        fi
        if [ -z "$binary_path" ]; then
            binary_path="${CUSTOM_INSTALL_PATH:-/usr/sbin}"
        fi
        echo "[INFO]: Cleaning binary installation files: ${binary_path}"
        rm -f "${binary_path}/tailscale" "${binary_path}/tailscaled" 2>/dev/null || true
        echo "[INFO]: Binary installation file cleanup complete"
    fi

    # Remove tailscale or tailscaled files in specified directories
    local directories="/etc/init.d /etc /etc/config /usr/bin /usr/sbin /tmp /var/lib"
    local binaries="tailscale tailscaled"

    echo "[INFO]: Cleaning tailscale related files..."
    for dir in $directories; do
        for bin in $binaries; do
            if [ -f "$dir/$bin" ] || [ -L "$dir/$bin" ]; then
                echo "[INFO]: Deleting file: $dir/$bin"
                rm -rf $dir/$bin
                echo "[INFO]: Deleted file: $dir/$bin"
            fi
        done
    done

    # Clean up install mode and variant markers
    rm -f "$TAILSCALE_MODE_MARKER" "$TAILSCALE_VARIANT_MARKER" 2>/dev/null || true
    cleanup_package_backups

    echo "[INFO]: Deleting tailscale virtual network interface..."
    ip link delete tailscale0
    echo "[INFO]: Tailscale uninstall complete"
    script_exit
}

# Function: Clean Unknown Files
remove_unknown_file() {
    while true; do
        echo "┌─ [WARNING]!!! Please confirm the following:"
        echo "│"
        echo "│ You are deleting Tailscale residual files. If these"
        echo "│ files were created by you, they should not be deleted."
        echo "│ Please cancel this operation!"
        echo "│ Please confirm your operation to avoid loss!"
        echo "└─"
        echo ""

        # Remove tailscale or tailscaled files in specified directories
        local directories="/etc/init.d /etc /etc/config /usr/bin /usr/sbin /tmp /var/lib"
        local files="tailscale tailscaled"

        echo "[INFO]: Scanning for tailscale residual files..."
        for dir in $directories; do
            for file in $files; do
                if [ -f "$dir/$file" ] || [ -L "$dir/$file" ]; then
                    echo "[INFO]: Found file: $dir/$file"
                fi
            done
        done

        read -n 1 -p "Confirm delete residual files? (y/N): " choice

        if [ "$choice" = "Y" ] || [ "$choice" = "y" ]; then
            echo "[INFO]: Starting to delete residual files..."
            tailscale_stoper

            for dir in $directories; do
                for file in $files; do
                    if [ -f "$dir/$file" ] || [ -L "$dir/$file" ]; then
                        echo "[INFO]: Deleting file: $dir/$file"
                        rm -rf $dir/$file
                        echo "[INFO]: Deleted file: $dir/$file"
                    fi
                done
            done

            echo "[INFO]: Deleting tailscale virtual network interface..."
            ip link delete tailscale0
            rm -f "$TAILSCALE_MODE_MARKER" "$TAILSCALE_VARIANT_MARKER" 2>/dev/null || true

            echo "[INFO]: All residual files deleted, restarting script..."
            sleep 2
            exec "$0" "$@"

            break
        else
            echo "[INFO]: Cancel delete residual files"
            break
        fi
    done
}

# Function: Clean Old Installation
clean_old_installation() {
    if [ "$IS_TAILSCALE_INSTALLED" = "true" ]; then
        echo "[INFO]: Cleaning old installation files..."
        local old_paths="/usr/bin/tailscale /usr/bin/tailscaled"
        for file in $old_paths; do
            if [ -f "$file" ]; then
                echo "[INFO]: Deleting old file: $file"
                rm -f "$file"
                echo "[INFO]: Removed old file: $file"
            fi
        done
        echo "[INFO]: Old file cleanup complete"
    else
        echo "[INFO]: No installed tailscale detected, skipping cleanup"
    fi

    # Always clean up binary install marker and custom path files
    if [ -f "$TAILSCALE_MODE_MARKER" ]; then
        local bin_path
        bin_path=$(cat "$TAILSCALE_MODE_MARKER" 2>/dev/null | cut -d':' -f2)
        if [ -n "$bin_path" ] && [ "$bin_path" != "/usr/sbin" ]; then
            # Restore the canonical init path first so package post-install
            # hooks cannot invoke the custom path after its binary is removed.
            if [ -f "/etc/init.d/tailscale" ]; then
                sed -i "s|${bin_path}/tailscaled|/usr/sbin/tailscaled|g" "/etc/init.d/tailscale" 2>/dev/null || true
            fi
            echo "[INFO]: Cleaning binary installation files: ${bin_path}"
            rm -f "${bin_path}/tailscale" "${bin_path}/tailscaled" 2>/dev/null || true
        fi
        rm -f "$TAILSCALE_MODE_MARKER" 2>/dev/null || true
        echo "[INFO]: Install marker cleaned"
    fi
}

# Function: Persistent Installation
# Cancel a guarded install: terminate the whole background process group
# (including wget/opkg children) and make sure it actually stopped
guard_cancel() {
    # setsid makes the background task its own process-group leader, so the
    # negative PID reaches every child process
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

# Re-run the install body in a detached session so a dropped SSH (especially a
# Tailscale connection) cannot terminate the script and leave a half-finished
# install. Args: mode (persistent|temp|binary), optional install path, optional
# "mode switch" flag. Returns the guard task's exit code; 2 means "cannot guard"
# (caller continues in the foreground).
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
        echo "[WARNING]: Cannot determine the script path, skipping the background guard mode"
        echo "[WARNING]: Consider running this script with nohup or tmux to survive a dropped connection"
        return 2
    fi

    local guard_log="/tmp/tailscale-install.log"
    # Guard against symlink attacks: a pre-placed symlink would make root
    # truncate an arbitrary file. If no safe replacement can be created,
    # disable logging rather than fall back to the suspicious path
    if [ -L "$guard_log" ]; then
        guard_log="$(mktemp /tmp/tailscale-install.XXXXXX 2>/dev/null)"
        if [ -z "$guard_log" ]; then
            guard_log="/dev/null"
            echo "[WARNING]: Log path is a symlink and no safe log file could be created, logging disabled"
        fi
    fi
    : >"$guard_log" 2>/dev/null || true

    echo ""
    echo "[INFO]: Installation/update will continue in a background session"
    echo "[INFO]: When operating over Tailscale or SSH, a dropped connection will not interrupt the install"
    echo "[INFO]: Log file: $guard_log"

    GUARD_INSTALL_PATH="$ipath" TS_GUARDED_RUN=true TS_FROM_MODE="$from_mode" \
        setsid sh "$0" --variant "$TAILSCALE_VARIANT" $guard_cmd --yes >>"$guard_log" 2>&1 </dev/null &
    local guard_pid=$!
    # On Ctrl-C/TERM terminate the whole background process group (including
    # wget/opkg children) and confirm it stopped, so "cancel" does not leave
    # an install running
    trap 'guard_cancel' INT TERM
    echo "[INFO]: Background task started (PID: $guard_pid), running..."
    echo ""
    local guard_waited=0
    while kill -0 "$guard_pid" 2>/dev/null && [ "$guard_waited" -lt 900 ]; do
        sleep 3
        guard_waited=$((guard_waited + 3))
    done
    if kill -0 "$guard_pid" 2>/dev/null; then
        echo ""
        echo "[WARNING]: Background task is still running (over 15 minutes), possibly slow network or retries"
        echo "[WARNING]: Please reconnect later and check the log: $guard_log"
        trap - INT TERM
        return 1
    fi
    local guard_rc=0
    wait "$guard_pid" 2>/dev/null
    guard_rc=$?
    trap - INT TERM
    # The install body ran in the background child; refresh the foreground state
    # variables or the menu keeps showing stale options
    check_tailscale_install_status 2>/dev/null || true
    echo ""
    echo "[INFO]: Installation/update finished (exit code: $guard_rc), last log lines:"
    echo "----------------------------------------------------------"
    tail -n 20 "$guard_log" 2>/dev/null
    echo "----------------------------------------------------------"
    return "$guard_rc"
}

# Guard the install on demand (called by each install function after confirmation).
# Returns 2 = continue in the foreground (already guarded / cron env / cannot guard);
# other values = installation result.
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
        echo "┌─ [WARNING]!!! Please confirm the following:"
        echo "│"
        echo "│ When using persistent installation, please ensure"
        if [ "$TAILSCALE_VARIANT" = "full" ]; then
            echo "│ your OpenWrt has > 30M free space (35M+ recommended,"
            echo "│ target variant: $TAILSCALE_VARIANT)."
        else
            echo "│ your OpenWrt has at least ${TAILSCALE_FILE_SIZE}M free space,"
            echo "│ recommended more than $(expr $TAILSCALE_FILE_SIZE \* 3)M."
        fi
        echo "│ If any error occurs during installation, you can"
        echo "│ report at: $REPO_URL/issues"
        echo "│ Provide feedback. Thank you for using! /<3"
        echo "└─"
        echo ""
        read -n 1 -p "Confirm using persistent installation method to install tailscale? (y/N): " choice

        if [ "$choice" != "Y" ] && [ "$choice" != "y" ]; then
            echo "[INFO]: Cancel persistent installation"
            return
        fi
    fi

    if [ "$TAILSCALE_VARIANT" = "full" ] && [ "$TAILSCALE_PERSISTENT_INSTALLABLE" != "true" ]; then
        echo "[ERROR]: Full variant unpacks to ~27-30M and free storage is insufficient (> 30M required); aborted without modifying current install" >&2
        return 1
    fi

    # When operating over SSH (especially a Tailscale connection), the install/update
    # briefly interrupts the network. Run the install body in a separate session so a
    # dropped connection cannot terminate the script and leave a half-finished install.
    maybe_guard_install persistent "" "$confirm2persistent_install"
    local guard_result=$?
    if [ "$guard_result" != "2" ]; then
        return "$guard_result"
    fi

    # In a mode switch, stop the service first (the old CLI still exists so
    # down/logout work), then clean up the old files
    if [ "$confirm2persistent_install" = "true" ] || [ "${TS_FROM_MODE:-false}" = "true" ]; then
        echo "[INFO]: Stopping existing tailscale service..."
        tailscale_stoper
    fi

    echo ""
    clean_old_installation

    if [ "$confirm2persistent_install" = "true" ] || [ "${TS_FROM_MODE:-false}" = "true" ]; then
        echo "[INFO]: Cleaning temporary files..."
        rm -rf /tmp/tailscale
        rm -rf /tmp/tailscaled
        rm -rf /usr/sbin/tailscale
        rm -rf /usr/sbin/tailscaled
        echo "[INFO]: Temporary file cleanup complete"
        # Drop the stale package-manager entry, or a same-version reinstall
        # would be skipped and leave no binaries
        pkg_remove_tailscale
    fi

    echo ""
    echo "[INFO]: Persistent installation in progress..."
    echo "[INFO]: Starting tailscale file download..."
    downloader

    # Refresh the package index when runtime deps (kmod-tun/ca-bundle) are not
    # yet installed so fresh OpenWrt images can resolve them
    local deps_ready=true
    if [ "$PACKAGE_MANAGER" = "opkg" ]; then
        for pkg in $PACKAGES_TO_CHECK; do
            opkg list-installed 2>/dev/null | grep -q "^$pkg " || { deps_ready=false; break; }
        done
        if ! $deps_ready; then
            echo "[INFO]: Missing runtime dependencies detected, refreshing opkg index..."
            opkg update || true
        fi
    elif [ "$PACKAGE_MANAGER" = "apk" ]; then
        for pkg in $PACKAGES_TO_CHECK; do
            apk info 2>/dev/null | grep -q "^$pkg$" || { deps_ready=false; break; }
        done
        if ! $deps_ready; then
            echo "[INFO]: Missing runtime dependencies detected, refreshing apk index..."
            apk update || true
        fi
    fi

    # Stop the service before installing: the post-install start would otherwise run
    # --cleanup against the running daemon, wiping its addresses and firewall rules
    # (procd does not restart the instance when the instance data is unchanged).
    echo "[INFO]: Stopping tailscale service before installation (network briefly interrupted)..."
    /etc/init.d/tailscale stop 2>/dev/null || true

    # The package manager still lists tailscale but the binary is missing
    # (leftover from an older conversion or an interrupted install): clear the
    # entry first, or a same-version install is skipped as "already installed"
    # and the post-install verification always fails
    if [ ! -f "/usr/sbin/tailscaled" ]; then
        if [ "$PACKAGE_MANAGER" = "apk" ] && apk info 2>/dev/null | grep -q "^tailscale$"; then
            echo "[INFO]: Stale package-manager entry found but files are missing, clearing it..."
            pkg_remove_tailscale
        elif [ "$PACKAGE_MANAGER" = "opkg" ] && opkg list-installed 2>/dev/null | grep -q "^tailscale "; then
            echo "[INFO]: Stale package-manager entry found but files are missing, clearing it..."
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
        echo "[INFO]: Installation attempt $install_attempt/3"
        if [ "$PACKAGE_MANAGER" = "opkg" ]; then
            echo "[INFO]: Installing/updating tailscale IPK package..."
            if opkg install --force-reinstall /tmp/$TAILSCALE_FILE.ipk; then
                install_success=true
                echo "[INFO]: IPK package installation successful"
                rm -f "/tmp/$TAILSCALE_FILE.ipk" "/tmp/$TAILSCALE_FILE.sha256"
                break
            else
                echo "[INFO]: IPK package installation failed, preparing to retry..."
            fi
        elif [ "$PACKAGE_MANAGER" = "apk" ]; then
            echo "[INFO]: Installing/updating tailscale APK package..."
            # OpenWrt 25.12.0 (apk-tools 3.0.2) lacks --force-reinstall; append it only
            # when supported, and fall back to apk extract if a reverse dependency keeps
            # an identical-hash entry and /usr/sbin/tailscaled is still missing.
            # shellcheck disable=SC2086
            if apk add $apk_add_flags "/tmp/$TAILSCALE_FILE.apk"; then
                if [ ! -x "/usr/sbin/tailscaled" ]; then
                    echo "[INFO]: Binaries missing after apk add, restoring files from APK package..."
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
                    echo "[INFO]: APK package installation successful"
                    rm -f "/tmp/$TAILSCALE_FILE.apk" "/tmp/$TAILSCALE_FILE.sha256"
                    break
                else
                    echo "[INFO]: /usr/sbin/tailscaled missing after APK install, preparing to retry..."
                fi
            else
                echo "[INFO]: APK package installation failed, preparing to retry..."
            fi
        fi
    done

    if ! $install_success; then
        echo "[ERROR]: Package installation failed after 3 retries, possible causes: insufficient device storage space, network connection issues, or unknown errors"
        echo "[ERROR]: Please check device storage space and network connection, then retry"
        rm -f "/tmp/$TAILSCALE_FILE.ipk" "/tmp/$TAILSCALE_FILE.apk" "/tmp/$TAILSCALE_FILE.sha256"
        # Try to restore the previous tailscale service so the device does not stay
        # unreachable and can be retried remotely
        echo "[INFO]: Attempting to restart tailscale service (previous version)..."
        /etc/init.d/tailscale start 2>/dev/null || true
        exit 1
    fi

    # Modified /etc files are protected by the package manager: the new version
    # stays as .apk-new/.opkg-new and must be promoted, or the init script still
    # points at the old custom path
    for pending in /etc/init.d/tailscale.apk-new /etc/init.d/tailscale.opkg-new; do
        if [ -f "$pending" ]; then
            mv -f "$pending" "/etc/init.d/tailscale" 2>/dev/null || true
            chmod +x "/etc/init.d/tailscale" 2>/dev/null || true
        fi
    done

    printf '%s\n' "$TAILSCALE_VARIANT" > "$TAILSCALE_VARIANT_MARKER" 2>/dev/null || true
    sync_cron_script_copy

    echo "[INFO]: Verifying installation status..."
    check_tailscale_install_status

    if [ "$TAILSCALE_INSTALL_STATUS" == "persistent" ] && [ "$IS_TAILSCALE_INSTALLED" == "true" ]; then
        echo "[INFO]: Persistent installation complete!"
        echo "[INFO]: Starting tailscale service..."
        # Start only when the service is not already running: when the package was really
        # installed, postinst may have started it; starting again would run --cleanup
        # against the live daemon and wipe its addresses and firewall rules
        if ! pidof tailscaled >/dev/null 2>&1; then
            /etc/init.d/tailscale start 2>/dev/null || true
            sleep 2
        fi
        if ! pidof tailscaled >/dev/null 2>&1; then
            echo "[WARNING]: Tailscale service did not start, trying again..."
            /etc/init.d/tailscale start 2>/dev/null || true
            sleep 2
        fi
        if pidof tailscaled >/dev/null 2>&1; then
            echo "[INFO]: Tailscale service started"
        else
            echo "[WARNING]: Tailscale service failed to start, run manually: /etc/init.d/tailscale start"
            exit 1
        fi

        if [ "$silent_install" != "true" ]; then
            echo ""
            echo "┌─ Tailscale installation & service startup complete!!!"
            echo "│"
            echo "│ You can now start using it as you wish!"
            echo "│ Direct startup: tailscale up"
            echo "│ If any problems occur after installation, you can"
            echo "│ report at: $REPO_URL/issues"
            echo "│ Provide feedback. Thank you for using! /<3"
            echo "└─"
            echo ""
            echo "[INFO]: Re-initializing script, please wait..."
            init "" "false"
        fi
    else
        echo "[ERROR]: Persistent installation failed, please check installation logs"
        exit 1
    fi
}

# Function: Switch from Temporary to Persistent Installation
temp_to_persistent() {
    persistent_install "true"
}

# Function: Temporary Installation
# Function: download/restore temp install files only (called by the boot wrapper
# when /tmp was cleared). Does not touch config, dependencies or service state;
# the outer init starts/stops the service
temp_download_only() {
    if [ "$TAILSCALE_VARIANT" = "full" ]; then
        echo "[ERROR]: Full variant provides .ipk/.apk packages only; temporary install is not supported" >&2
        exit 1
    fi
    local attempt_range="1 2 3"
    local attempt_timeout=20
    local sha_file="/tmp/tailscaled.sha256"
    local file_path="/tmp/tailscaled"
    local tmp_path="${file_path}.new"

    echo "[INFO]: Restoring temp install files (download only)..."
    for attempt_times in $attempt_range; do
        echo "[INFO]: Download attempt $attempt_times/3"
        if ! wget -cO "$tmp_path" "${TAILSCALE_URL}/${DEVICE_TARGET}/tailscaled"; then
            rm -f "$tmp_path"
            if [ "$attempt_times" = "3" ]; then
                echo "[ERROR]: Tailscaled file failed to download three times"
                exit 1
            fi
            continue
        fi

        wget -cO "$sha_file" --timeout="$attempt_timeout" "${TAILSCALE_URL}/${DEVICE_TARGET}/bin.sha256"
        printf '%s' "$(cat "$sha_file" | tr -d '\n\r')" > "$sha_file"
        printf '  %s\n' "$tmp_path" >> "$sha_file"

        if [ ! -s "$sha_file" ] || ! sha256sum -c "$sha_file" >/dev/null 2>&1; then
            rm -f "$tmp_path" "$sha_file"
            if [ "$attempt_times" = "3" ]; then
                echo "[ERROR]: Tailscaled file verification failed"
                exit 1
            fi
            sleep 3
        else
            rm -f "$sha_file"
            mv -f "$tmp_path" "$file_path"
            chmod +x "$file_path" 2>/dev/null || true
            ln -sf /tmp/tailscaled /tmp/tailscale
            echo "[INFO]: Temp install files restored"
            return 0
        fi
    done
}

temp_install() {
    local confirm2temp_install=$1
    local silent_install=$2

    if [ "$TAILSCALE_VARIANT" = "full" ]; then
        echo "[ERROR]: Full variant provides .ipk/.apk packages only; use --persistent-install or specify --variant standard / tiny" >&2
        exit 1
    fi

    if [ "$silent_install" != "true" ]; then
        echo "┌─ [WARNING]!!! Please confirm the following:"
        echo "│"
        echo "│ Temporary installation places tailscale files in /tmp"
        echo "│ directory, /tmp directory will be cleared after"
        echo "│ device restart. If the script fails to re-download"
        echo "│ tailscale after restart, tailscale will not work"
        echo "│ properly, all your services relying on tailscale will"
        echo "│ fail. Please understand and confirm this information"
        echo "│ to avoid loss. Thank you! If persistent installation"
        echo "│ is possible, we recommend you use persistent method!"
        echo "│ If any error occurs during installation, you can"
        echo "│ report at: $REPO_URL/issues"
        echo "│ Provide feedback. Thank you for using! /<3"
        echo "└─"
        echo ""
        read -n 1 -p "Confirm using temporary installation method to install tailscale? (y/N): " choice

        if [ "$choice" != "Y" ] && [ "$choice" != "y" ]; then
            echo "[INFO]: Cancel temporary installation"
            return
        fi
    fi

    # The install body runs in a detached session to survive a dropped SSH connection
    maybe_guard_install temp "" "$confirm2temp_install"
    local guard_result=$?
    if [ "$guard_result" != "2" ]; then
        return "$guard_result"
    fi

    # In a mode switch, stop the service first (the old CLI still exists so
    # down/logout work), then clean up the old files
    if [ "$confirm2temp_install" = "true" ] || [ "${TS_FROM_MODE:-false}" = "true" ]; then
        echo "[INFO]: Stopping existing tailscale service..."
        tailscale_stoper
    fi

    echo ""
    clean_old_installation

    if [ "$confirm2temp_install" = "true" ] || [ "${TS_FROM_MODE:-false}" = "true" ]; then
        echo "[INFO]: Cleaning persistent installation files..."
        rm -rf /usr/sbin/tailscale
        rm -rf /usr/sbin/tailscaled
        echo "[INFO]: Persistent installation file cleanup complete"
        # Drop the stale package-manager entry, or a same-version reinstall
        # would be skipped and leave no binaries
        pkg_remove_tailscale
    fi

    echo ""
    echo "[INFO]: Temporary installation in progress..."

    local attempt_range="1 2 3"
    local attempt_timeout=20

    local sha_file="/tmp/tailscaled.sha256"
    local file_path="/tmp/tailscaled"
    # Download to a temp file and atomically replace after verification:
    # writing to a running binary fails with "Text file busy", and the old
    # failure cleanup used to delete the running binary and break the service
    local tmp_path="${file_path}.new"

    for attempt_times in $attempt_range; do
        echo "[INFO]: Download attempt $attempt_times/3"
        echo "[INFO]: Downloading tailscaled binary file..."
        if ! wget -cO "$tmp_path" "${TAILSCALE_URL}/${DEVICE_TARGET}/tailscaled"; then
            rm -f "$tmp_path"
            if [ "$attempt_times" == "3" ]; then
                echo "[ERROR]: Tailscaled file failed to download three times, possible causes: network connection issues"
                echo "[ERROR]: Please check the network connection and retry"
                exit 1
            fi
            echo "[INFO]: Download failed, preparing to retry..."
            continue
        fi

        echo "[INFO]: Downloading configuration files and init scripts..."
        wget -cO "$sha_file" --timeout="$attempt_timeout"  "${TAILSCALE_URL}/${DEVICE_TARGET}/bin.sha256"
        # Preserve existing config: only write the default on first install
        if [ ! -f "/etc/config/tailscale" ]; then
            wget -O "/etc/config/tailscale" --timeout="$attempt_timeout" "${TAILSCALE_URL}/${DEVICE_TARGET}/tailscale.conf"
        fi
        # init script has no checksum: download it in full; -c resume could
        # append corrupt bytes to an existing file
        wget -O  "/etc/init.d/tailscale" --timeout="$attempt_timeout" "${TAILSCALE_URL}/${DEVICE_TARGET}/tailscale.init"

        printf '%s' "$(cat "$sha_file" | tr -d '\n\r')" > "$sha_file"
        printf '  %s\n' "$tmp_path" >> "$sha_file"

        echo "[INFO]: Verifying file integrity..."
        if [ ! -s "$sha_file" ] || ! sha256sum -c "$sha_file" >/dev/null 2>&1; then
            rm -f "$tmp_path" "$sha_file"
            if [ "$attempt_times" == "3" ]; then
                echo "[ERROR]: Tailscaled file failed to download three times, possible causes: file corruption or unstable network"
                echo "[ERROR]: Please check the network and retry"
                exit 1
            fi
            echo "[INFO]: Tailscale file verification failed, attempting to re-download..."
            sleep 3
        else
            echo "[INFO]: Tailscale file verification passed!"
            rm -f "$sha_file"
            mv -f "$tmp_path" "$file_path"
            chmod +x "$file_path" 2>/dev/null || true
            break
        fi
    done

    echo "[INFO]: Creating startup scripts..."
    echo "$TMP_TAILSCALE" > /usr/sbin/tailscale
    cat > /usr/sbin/tailscaled <<EOF
#!/bin/sh
set -e
if [ -f "/tmp/tailscaled" ]; then
    exec /tmp/tailscaled "\$@"
else
    # /tmp was cleared (e.g. after reboot): download files only,
    # the outer init starts/stops the service
    /usr/sbin/install.sh --variant ${TAILSCALE_VARIANT} --tempinstall --download-only
    exec /tmp/tailscaled "\$@"
fi
EOF
    ln -sf /tmp/tailscaled /tmp/tailscale
    printf '%s\n' "$TAILSCALE_VARIANT" > "$TAILSCALE_VARIANT_MARKER" 2>/dev/null || true
    sync_cron_script_copy

    # Pin the installer to a root-owned path: after /tmp is cleared, the
    # /usr/sbin/tailscaled wrapper calls /usr/sbin/install.sh to re-download
    if [ -f "$0" ] && cp "$0" /usr/sbin/install.sh 2>/dev/null; then
        chmod 755 /usr/sbin/install.sh 2>/dev/null || true
    fi

    # Dependency packages (kmod-tun etc.) are required for temp installs too;
    # keep CLI and menu installs consistent
    if [ "$PACKAGE_MANAGER" = "opkg" ] || [ "$PACKAGE_MANAGER" = "apk" ]; then
        echo "[INFO]: Installing dependency packages..."
        local pkg_install_success=false
        local pkg_attempt_range="1 2 3"

        for pkg_attempt in $pkg_attempt_range; do
            echo "[INFO]: Dependency package installation attempt $pkg_attempt/3"
            if [ "$PACKAGE_MANAGER" = "opkg" ]; then
                # Check first: if everything is installed, no package source
                # access is needed and an unreachable source must not block it
                local deps_ready=true
                for pkg in $PACKAGES_TO_CHECK; do
                    opkg list-installed 2>/dev/null | grep -q "^$pkg " || { deps_ready=false; break; }
                done
                if $deps_ready; then
                    pkg_install_success=true
                    echo "[INFO]: All dependency packages already installed, skipping source update"
                    break
                fi

                echo "[INFO]: Updating opkg package list..."
                opkg update || continue
                echo "[INFO]: Installing dependency packages: $PACKAGES_TO_CHECK"
                opkg install $PACKAGES_TO_CHECK || continue

                local all_installed=true
                for pkg in $PACKAGES_TO_CHECK; do
                    opkg list-installed | grep -q "^$pkg " || { all_installed=false; break; }
                done

                if $all_installed; then
                    pkg_install_success=true
                    echo "[INFO]: All dependency packages installed successfully"
                    break
                fi
            elif [ "$PACKAGE_MANAGER" = "apk" ]; then
                # Check first: if everything is installed, no package source
                # access is needed and an unreachable source must not block it
                local deps_ready=true
                for pkg in $PACKAGES_TO_CHECK; do
                    apk info 2>/dev/null | grep -q "^$pkg$" || { deps_ready=false; break; }
                done
                if $deps_ready; then
                    pkg_install_success=true
                    echo "[INFO]: All dependency packages already installed, skipping source update"
                    break
                fi

                echo "[INFO]: Updating apk package list..."
                apk update || continue
                echo "[INFO]: Installing dependency packages: $PACKAGES_TO_CHECK"
                apk add --no-cache $PACKAGES_TO_CHECK || continue

                local all_installed=true
                for pkg in $PACKAGES_TO_CHECK; do
                    apk info | grep -q "^$pkg$" || { all_installed=false; break; }
                done

                if $all_installed; then
                    pkg_install_success=true
                    echo "[INFO]: All dependency packages installed successfully"
                    break
                fi
            fi
        done

        if ! $pkg_install_success; then
            echo "[ERROR]: Dependency package installation failed after 3 retries, possible causes: network connection issues or package source unavailable"
            exit 1
        fi
    fi

    echo "[INFO]: Setting file permissions..."
    chmod +x /etc/init.d/tailscale
    chmod +x /usr/sbin/tailscale
    chmod +x /usr/sbin/tailscaled
    chmod +x /tmp/tailscale
    chmod +x /tmp/tailscaled

    echo "[INFO]: Temporary installation complete!"
    echo "[INFO]: Starting tailscale service..."

    /etc/init.d/tailscale enable
    # Full restart: on update this stops the old process before starting the new binary,
    # avoiding --cleanup against a running daemon (which wipes addresses and firewall rules)
    /etc/init.d/tailscale restart 2>/dev/null || /etc/init.d/tailscale start 2>/dev/null || true

    sleep 3

    if pidof tailscaled >/dev/null 2>&1; then
        echo "[INFO]: Tailscale service started"
    else
        echo "[WARNING]: Tailscale service failed to start, run manually: /etc/init.d/tailscale restart"
        exit 1
    fi

    sleep 2
    check_tailscale_install_status

    if [ "$TAILSCALE_INSTALL_STATUS" == "temp" ] && [ "$IS_TAILSCALE_INSTALLED" == "true" ]; then
        if [ "$silent_install" != "true" ]; then
            echo "[INFO]: Tailscale service startup complete"
            echo ""
            echo "┌─ Tailscale installation & service startup complete!!!"
            echo "│"
            echo "│ You can now start using it as you wish!"
            echo "│ Direct startup: tailscale up"
            echo "│ If any problems occur after installation, you can"
            echo "│ report at: $REPO_URL/issues"
            echo "│ Provide feedback. Thank you for using! /<3"
            echo "└─"
            echo ""
            echo "[INFO]: Re-initializing script, please wait..."
            init "" "false"
        fi
    else
        echo "[ERROR]: Temporary installation failed, please check installation logs"
        exit 1
    fi
}

# Function: Switch from Persistent to Temporary Installation
persistent_to_temp() {
    temp_install "true"
}

# ──────────────────────────────────────────────
# Binary Installation Mode
# ──────────────────────────────────────────────

# Function: Validate install path
validate_install_path() {
    local path="$1"

    if [ -z "$path" ]; then
        echo "[ERROR]: Install path is empty"
        return 1
    fi

    # Only safe characters, so marker parsing/sed substitution/command building
    # cannot be broken by special characters
    case "$path" in
        *[!A-Za-z0-9_./-]*)
            echo "[ERROR]: Install path may only contain letters/digits/._- : ${path}"
            return 1
            ;;
    esac

    local blocked_paths="/ /bin /boot /dev /etc /lib /proc /sbin /sys /usr /usr/bin /usr/lib /var /rom /overlay"
    for bp in $blocked_paths; do
        if [ "$path" = "$bp" ] || [ "$path" = "${bp}/" ]; then
            echo "[ERROR]: Refusing to install to system directory: ${path}"
            return 1
        fi
    done

    local check_path=""
    local IFS='/'
    for part in $path; do
        [ -z "$part" ] && continue
        check_path="${check_path}/${part}"
        if [ -e "$check_path" ] && [ ! -d "$check_path" ]; then
            echo "[ERROR]: ${check_path} already exists and is not a directory"
            return 1
        fi
    done

    local parent_dir
    if [ -d "$path" ]; then
        parent_dir="$path"
    else
        parent_dir=$(dirname "$path" 2>/dev/null)
        while [ ! -d "$parent_dir" ] && [ "$parent_dir" != "/" ]; do
            parent_dir=$(dirname "$parent_dir" 2>/dev/null)
        done
    fi

    if [ -d "$parent_dir" ]; then
        if [ ! -w "$parent_dir" ]; then
            echo "[ERROR]: Parent directory ${parent_dir} is not writable"
            return 1
        fi
    fi

    echo "[INFO]: Path validation passed: ${path}"
    return 0
}

# Function: Binary Installation
# Function: download the config and init script required by binary mode
# (shared by the normal and tight replacement paths). Files are downloaded to
# a temp file and verified before an atomic replace; on failure the original
# is kept and the update aborts, so an interrupted download cannot corrupt the
# existing script and break service startup
binary_fetch_support_files() {
    local attempt_timeout=20
    local dl_tmp="/tmp/tailscale-support.download"
    local attempt_times

    echo "[INFO]: Downloading configuration files and init scripts..."

    # Config is only written when missing; download it to a temp file first
    if [ ! -f "/etc/config/tailscale" ]; then
        local cfg_ok="false"
        for attempt_times in 1 2 3; do
            rm -f "$dl_tmp"
            if wget -O "$dl_tmp" --timeout="$attempt_timeout" "${TAILSCALE_URL}/${DEVICE_TARGET}/tailscale.conf" \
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
            echo "[ERROR]: Config download failed, aborting the update"
            exit 1
        fi
    fi

    # Init script: download to a temp file, verify (non-empty + syntax), then replace
    for attempt_times in 1 2 3; do
        rm -f "$dl_tmp"
        if wget -O "$dl_tmp" --timeout="$attempt_timeout" "${TAILSCALE_URL}/${DEVICE_TARGET}/tailscale.init" \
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

    echo "[ERROR]: Init script download or verification failed, aborting the update"
    echo "[ERROR]: The existing init script was not touched"
    exit 1
}

# Function: on TERM/INT during the critical replacement phase, roll the old
# program back and restore the service before exiting (installed as a trap by
# binary_tight_replace around the destructive phase)
tight_cancel_rollback() {
    trap '' TERM INT
    echo "[WARNING]: Cancel received, rolling back the old program and restoring the service..."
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
            echo "[INFO]: Old program restored and service restarted"
        else
            rm -f "${target}.new"
            echo "[WARNING]: Rollback placement failed, restore manually: cp $BINARY_ROLLBACK_FILE $target"
        fi
    else
        echo "[WARNING]: No rollback copy available"
    fi
    exit 130
}

# Function: tight replacement of the binary when the target cannot fit the
# download. Flow: stage+verify in /tmp -> fetch config/init -> backup the old
# binary (mandatory) -> stop service -> delete old (frees space) -> place and
# verify -> keep the backup for the outer start verification; restore on failure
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
        echo "[INFO]: Download attempt $attempt_times/3 (staging to /tmp)"
        if ! wget -cO "$stage" "${TAILSCALE_URL}/${DEVICE_TARGET}/tailscaled"; then
            rm -f "$stage"
            if [ "$attempt_times" = "3" ]; then
                echo "[ERROR]: Tailscaled file failed to download three times, possible causes: network connection issues"
                echo "[ERROR]: The old program is untouched and the service keeps running"
                exit 1
            fi
            continue
        fi

        wget -cO "$sha_file" --timeout="$attempt_timeout" "${TAILSCALE_URL}/${DEVICE_TARGET}/bin.sha256"
        expected_sha=$(cat "$sha_file" 2>/dev/null | tr -d '\n\r')
        printf '%s' "$expected_sha" > "$sha_file"
        printf '  %s\n' "$stage" >> "$sha_file"

        if [ -z "$expected_sha" ] || ! sha256sum -c "$sha_file" >/dev/null 2>&1; then
            rm -f "$stage" "$sha_file"
            expected_sha=""
            if [ "$attempt_times" = "3" ]; then
                echo "[ERROR]: Tailscaled file verification failed"
                echo "[ERROR]: The old program is untouched and the service keeps running"
                exit 1
            fi
            sleep 3
        else
            echo "[INFO]: Staged file verification passed"
            break
        fi
    done
    rm -f "$sha_file"

    # Config and init script (shared initialization flow with the normal path)
    binary_fetch_support_files

    # With an old program present the backup must succeed before any
    # destructive step; otherwise abort
    if [ -f "$file_path" ]; then
        rm -f "$rollback"
        if cp "$file_path" "$rollback" 2>/dev/null && [ -f "$rollback" ] && [ -s "$rollback" ]; then
            BINARY_ROLLBACK_FILE="$rollback"
            BINARY_TIGHT_PATH="$file_path"
            echo "[INFO]: Old program backed up for rollback"
        else
            rm -f "$rollback" "$stage"
            echo "[ERROR]: Could not back up the old program; aborting so a failed update cannot lose tailscale"
            echo "[ERROR]: The old program is untouched and the service keeps running"
            exit 1
        fi
    fi

    # Critical replacement phase: on TERM/INT roll back and restore the service
    # before exiting, so a cancel cannot leave a missing binary
    if [ -n "$BINARY_ROLLBACK_FILE" ]; then
        trap 'tight_cancel_rollback' TERM INT
    fi

    echo "[INFO]: Stopping the service and replacing the binary (do not power off)..."
    /etc/init.d/tailscale stop 2>/dev/null || true
    sleep 1
    # Confirm the service stopped: the old file's blocks are only released when
    # the process exits, and the space math depends on that
    if pidof tailscaled >/dev/null 2>&1; then
        for p in $(pidof tailscaled); do
            kill "$p" 2>/dev/null || true
        done
        sleep 1
    fi
    if pidof tailscaled >/dev/null 2>&1; then
        echo "[ERROR]: Service did not stop, aborting the replacement (old program untouched)"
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
        echo "[WARNING]: Placement failed or checksum mismatch, retry $attempt_times/3"
        rm -f "$final_tmp"
        sleep 1
    done

    if [ "$got" = "1" ]; then
        chmod +x "$file_path" 2>/dev/null || true
        rm -f "$stage"
        echo "[INFO]: Tight replacement complete (rollback backup kept until start verification)"
        return 0
    fi

    echo "[ERROR]: Placing the new binary failed"
    if [ -n "$BINARY_ROLLBACK_FILE" ] && [ -f "$BINARY_ROLLBACK_FILE" ]; then
        echo "[INFO]: Rolling back the old program..."
        # Remove the new file first to free space, or the rollback copy may
        # fail to fit
        rm -f "$file_path"
        if cp "$BINARY_ROLLBACK_FILE" "$final_tmp" 2>/dev/null \
            && [ "$(wc -c < "$final_tmp" 2>/dev/null || echo 0)" = "$(wc -c < "$BINARY_ROLLBACK_FILE" 2>/dev/null || echo 1)" ] \
            && mv -f "$final_tmp" "$file_path" 2>/dev/null; then
            chmod +x "$file_path" 2>/dev/null || true
            rm -f "$BINARY_ROLLBACK_FILE"
            BINARY_ROLLBACK_FILE=""
            /etc/init.d/tailscale start 2>/dev/null || true
            echo "[INFO]: Old program restored and service restart attempted"
        else
            rm -f "$final_tmp"
            echo "[WARNING]: Rollback placement failed (out of space?), restore manually: cp $BINARY_ROLLBACK_FILE $file_path"
        fi
    else
        echo "[WARNING]: No rollback copy; the verified new file is still at $stage and can be copied manually"
    fi
    exit 1
}

binary_install() {
    local confirm2binary_install=$1
    local silent_install=$2

    if [ "$TAILSCALE_VARIANT" = "full" ]; then
        echo "[ERROR]: Full variant provides .ipk/.apk packages only; use --persistent-install or specify --variant standard / tiny" >&2
        exit 1
    fi

    # Determine install path
    local install_path="${GUARD_INSTALL_PATH:-${CUSTOM_INSTALL_PATH:-/usr/sbin}}"
    # Restore the path from the marker only when neither CUSTOM_INSTALL_PATH nor
    # GUARD_INSTALL_PATH is set: a guard child carries the new path explicitly
    # and must not be overridden by the old marker
    if [ -z "$CUSTOM_INSTALL_PATH" ] && [ -z "$GUARD_INSTALL_PATH" ] && [ -f "$TAILSCALE_MODE_MARKER" ]; then
        local marker_path
        marker_path=$(cat "$TAILSCALE_MODE_MARKER" 2>/dev/null | cut -d':' -f2)
        if [ -n "$marker_path" ]; then
            install_path="$marker_path"
            echo "[INFO]: Restored install path from marker: ${install_path}"
        fi
    fi
    # Ensure absolute path
    if ! echo "$install_path" | grep -q "^/"; then
        install_path="$(cd "$(pwd)" 2>/dev/null; pwd)/${install_path}"
    fi
    if [ -z "$install_path" ]; then
        install_path="/usr/sbin"
    fi

    # Validate path
    validate_install_path "$install_path" || exit 1

    if [ "$silent_install" != "true" ]; then
        echo "┌─ [WARNING]!!! Please confirm the following:"
        echo "│"
        echo "│ Binary installation mode will download the tailscaled"
        echo "│ executable directly to the specified path."
        if [ -n "$CUSTOM_INSTALL_PATH" ]; then
            echo "│ Install path: ${install_path}"
            echo "│ Please ensure the target device has enough space (at least ${TAILSCALE_FILE_SIZE}M; tight replacement is used otherwise)"
        fi
        echo "│ This mode does NOT use opkg/apk package manager."
        echo "│ It will still try to install dependencies via package"
        echo "│ manager if available."
        echo "│ If package manager is unavailable, you need to manually"
        echo "│ install the following dependencies:"
        echo "│   ${PACKAGES_TO_CHECK}"
        echo "│ If any error occurs during installation, you can"
        echo "│ report at: ${REPO_URL}/issues"
        echo "│ Provide feedback. Thank you for using! /<3"
        echo "└─"
        echo ""
        read -n 1 -p "Confirm using binary installation method to install tailscale? (y/N): " choice

        if [ "$choice" != "Y" ] && [ "$choice" != "y" ]; then
            echo "[INFO]: Cancel binary installation"
            return
        fi
    fi

    # Create install directory
    mkdir -p "${install_path}" 2>/dev/null || {
        echo "[ERROR]: Cannot create install directory ${install_path}"
        echo "[ERROR]: Please check path permissions"
        exit 1
    }

    # Check target path available space (before entering the guard, so an
    # interactive user actually sees the warning)
    # df free space already excludes the old file; a direct replace only needs
    # room for the new file. If that does not fit but /tmp can hold both the
    # staged download and the old-program backup, use the tight path
    local target_avail=$(df -Pk "${install_path}" 2>/dev/null | awk 'NR==2 {print $(NF-2)}')
    local tight_replace="false"
    local need_kb=$((TAILSCALE_FILE_SIZE * 1024))
    local old_kb=0
    if [ -f "${install_path}/tailscaled" ]; then
        old_kb=$(( $(wc -c < "${install_path}/tailscaled" 2>/dev/null || echo 0) / 1024 ))
    fi
    if [ -n "$target_avail" ] && [ "$target_avail" -lt "$((need_kb + 1024))" ] 2>/dev/null; then
        echo "[WARNING]: Target path ${install_path} has insufficient free space (needs about ${TAILSCALE_FILE_SIZE}M for the new file)"
        echo "[WARNING]: Currently available: $((target_avail / 1024))M"
        local target_dev tmp_dev tmp_avail
        target_dev=$(df -Pk "${install_path}" 2>/dev/null | awk 'NR==2 {print $1}')
        tmp_dev=$(df -Pk /tmp 2>/dev/null | awk 'NR==2 {print $1}')
        tmp_avail=$(df -Pk /tmp 2>/dev/null | awk 'NR==2 {print $(NF-2)}')
        if [ -n "$tmp_dev" ] && [ "$tmp_dev" != "$target_dev" ] \
            && [ -n "$tmp_avail" ] && [ "$tmp_avail" -ge "$((need_kb + old_kb + 2048))" ] 2>/dev/null \
            && [ $((target_avail + old_kb)) -ge $((need_kb + 1024)) ] 2>/dev/null; then
            tight_replace="true"
            echo "[WARNING]: Using the tight replacement path (stage+verify and back up the old program via /tmp, then replace)"
            echo "[WARNING]: Do not power off or force-reboot during the update, or tailscale may not start"
        else
            echo "[ERROR]: Not enough target space, and /tmp cannot stage the new file plus the old-program backup (needs a different filesystem with enough room)"
            echo "[ERROR]: Free space on the target path (or use USB storage) and retry"
            exit 1
        fi
    fi

    # The install body runs in a detached session to survive a dropped SSH connection
    maybe_guard_install binary "$install_path" "$confirm2binary_install"
    local guard_result=$?
    if [ "$guard_result" != "2" ]; then
        return "$guard_result"
    fi

    # In a mode switch, stop the service first (the old CLI still exists so
    # down/logout work), then clean up the old files
    if [ "$confirm2binary_install" = "true" ] || [ "${TS_FROM_MODE:-false}" = "true" ]; then
        echo "[INFO]: Stopping existing tailscale service..."
        tailscale_stoper
    fi

    echo ""
    # Same-mode updates keep the old binary until the verified atomic replace;
    # a failed download leaves the previous program working (cleanup only on switch)
    if [ "$confirm2binary_install" = "true" ] || [ "${TS_FROM_MODE:-false}" = "true" ]; then
        clean_old_installation
    fi

    if [ "$confirm2binary_install" = "true" ] || [ "${TS_FROM_MODE:-false}" = "true" ]; then
        echo "[INFO]: Cleaning old installation files..."
        rm -rf /tmp/tailscale /tmp/tailscaled
        echo "[INFO]: Cleanup complete"
        # Drop the stale package-manager entry, or a same-version reinstall
        # would be skipped and leave no binaries
        pkg_remove_tailscale
    fi

    echo ""
    echo "[INFO]: Binary installation in progress..."
    echo "[INFO]: Install path: ${install_path}"

    local attempt_range="1 2 3"
    local attempt_timeout=20

    local sha_file="/tmp/tailscaled.sha256"
    local file_path="${install_path}/tailscaled"
    # Download to a temp file and atomically replace after verification (same
    # reason as the temp install: avoid ETXTBSY and never delete a running binary)
    local tmp_path="${file_path}.new"
    BINARY_ROLLBACK_FILE=""

    if [ "$tight_replace" = "true" ]; then
        # Less than 2x space: tight replacement (stage via /tmp, rollback on failure)
        binary_tight_replace
    else
    for attempt_times in $attempt_range; do
        echo "[INFO]: Download attempt $attempt_times/3"
        echo "[INFO]: Downloading tailscaled binary file..."
        if ! wget -cO "$tmp_path" "${TAILSCALE_URL}/${DEVICE_TARGET}/tailscaled"; then
            rm -f "$tmp_path"
            if [ "$attempt_times" = "3" ]; then
                echo "[ERROR]: Tailscaled file failed to download three times, possible causes: network connection issues"
                echo "[ERROR]: Please check the network connection and retry"
                exit 1
            fi
            echo "[INFO]: Download failed, preparing to retry..."
            continue
        fi

        wget -cO "$sha_file" --timeout="$attempt_timeout" "${TAILSCALE_URL}/${DEVICE_TARGET}/bin.sha256"
        # Config and init script (shared initialization flow with the tight path)
        binary_fetch_support_files

        printf '%s' "$(cat "$sha_file" | tr -d '\n\r')" > "$sha_file"
        printf '  %s\n' "$tmp_path" >> "$sha_file"

        echo "[INFO]: Verifying file integrity..."
        if [ ! -s "$sha_file" ] || ! sha256sum -c "$sha_file" >/dev/null 2>&1; then
            rm -f "$tmp_path" "$sha_file"
            if [ "$attempt_times" = "3" ]; then
                echo "[ERROR]: Tailscaled file failed to download three times, possible causes: file corruption or unstable network"
                echo "[ERROR]: Please check the network and retry"
                exit 1
            fi
            echo "[INFO]: Tailscale file verification failed, attempting to re-download..."
            sleep 3
        else
            echo "[INFO]: Tailscale file verification passed!"
            rm -f "$sha_file"
            mv -f "$tmp_path" "$file_path"
            chmod +x "$file_path" 2>/dev/null || true
            break
        fi
    done
    fi

    # Set executable permissions
    chmod +x "$file_path" 2>/dev/null

    # Create install mode marker
    echo "binary:${install_path}" > "$TAILSCALE_MODE_MARKER" 2>/dev/null || true
    printf '%s\n' "$TAILSCALE_VARIANT" > "$TAILSCALE_VARIANT_MARKER" 2>/dev/null || true
    sync_cron_script_copy

    # Create tailscale -> tailscaled symlink in the install path
    ln -sf "tailscaled" "${install_path}/tailscale" 2>/dev/null || true

    # If install path is not /usr/sbin, create symlinks in /usr/sbin pointing to actual location
    if [ "$install_path" != "/usr/sbin" ]; then
        ln -sf "${install_path}/tailscaled" "/usr/sbin/tailscaled" 2>/dev/null || true
        ln -sf "${install_path}/tailscale" "/usr/sbin/tailscale" 2>/dev/null || true
    fi

    # Install dependency packages (if package manager available)
    if [ -n "$PACKAGE_MANAGER" ]; then
        echo "[INFO]: Installing dependency packages..."
        local pkg_install_success=false
        local pkg_attempt_range="1 2 3"

        for pkg_attempt in $pkg_attempt_range; do
            echo "[INFO]: Dependency package installation attempt $pkg_attempt/3"
            if [ "$PACKAGE_MANAGER" = "opkg" ]; then
                # Check first: if everything is installed, no package source
                # access is needed and an unreachable source must not block it
                local deps_ready=true
                for pkg in $PACKAGES_TO_CHECK; do
                    opkg list-installed 2>/dev/null | grep -q "^$pkg " || { deps_ready=false; break; }
                done
                if $deps_ready; then
                    pkg_install_success=true
                    echo "[INFO]: All dependency packages already installed, skipping source update"
                    break
                fi

                echo "[INFO]: Updating opkg package list..."
                opkg update || continue
                echo "[INFO]: Installing dependency packages: $PACKAGES_TO_CHECK"
                opkg install $PACKAGES_TO_CHECK || continue

                local all_installed=true
                for pkg in $PACKAGES_TO_CHECK; do
                    opkg list-installed | grep -q "^$pkg " || { all_installed=false; break; }
                done

                if $all_installed; then
                    pkg_install_success=true
                    echo "[INFO]: All dependency packages installed successfully"
                    break
                fi
            elif [ "$PACKAGE_MANAGER" = "apk" ]; then
                # Check first: if everything is installed, no package source
                # access is needed and an unreachable source must not block it
                local deps_ready=true
                for pkg in $PACKAGES_TO_CHECK; do
                    apk info 2>/dev/null | grep -q "^$pkg$" || { deps_ready=false; break; }
                done
                if $deps_ready; then
                    pkg_install_success=true
                    echo "[INFO]: All dependency packages already installed, skipping source update"
                    break
                fi

                echo "[INFO]: Updating apk package list..."
                apk update || continue
                echo "[INFO]: Installing dependency packages: $PACKAGES_TO_CHECK"
                apk add --no-cache $PACKAGES_TO_CHECK || continue

                local all_installed=true
                for pkg in $PACKAGES_TO_CHECK; do
                    apk info | grep -q "^$pkg$" || { all_installed=false; break; }
                done

                if $all_installed; then
                    pkg_install_success=true
                    echo "[INFO]: All dependency packages installed successfully"
                    break
                fi
            fi
        done

        if ! $pkg_install_success; then
            echo "[WARNING]: Some dependency packages failed to install"
            echo "[WARNING]: Please manually install: $PACKAGES_TO_CHECK"
            echo "[WARNING]: Missing dependencies may cause tailscale to malfunction"
        fi
    else
        echo "[WARNING]: No package manager detected, please ensure the following dependencies are manually installed:"
        echo "[WARNING]:   $PACKAGES_TO_CHECK"
    fi

    # Update binary path in init.d script if different from default
    local initd_path="${install_path}"
    if [ "$install_path" = "/usr/sbin" ] && [ -f "$TAILSCALE_MODE_MARKER" ]; then
        local marker_path
        marker_path=$(cat "$TAILSCALE_MODE_MARKER" 2>/dev/null | cut -d':' -f2)
        [ -n "$marker_path" ] && initd_path="$marker_path"
    fi
    if [ "$initd_path" != "/usr/sbin" ]; then
        echo "[INFO]: Updating binary path in init.d script..."
        if [ -f "/etc/init.d/tailscale" ]; then
            sed -i "s|/usr/sbin/tailscaled|${initd_path}/tailscaled|g" "/etc/init.d/tailscale" 2>/dev/null || true
        fi
    fi

    echo "[INFO]: Setting file permissions..."
    chmod +x "/etc/init.d/tailscale" 2>/dev/null || true
    chmod +x "/usr/sbin/tailscale" 2>/dev/null || true
    chmod +x "/usr/sbin/tailscaled" 2>/dev/null || true

    echo "[INFO]: Binary installation complete!"
    echo "[INFO]: Starting tailscale service..."

    /etc/init.d/tailscale enable 2>/dev/null || true
    # Full restart: on update this stops the old process before starting the new binary,
    # avoiding --cleanup against a running daemon (which wipes addresses and firewall rules)
    /etc/init.d/tailscale restart 2>/dev/null || /etc/init.d/tailscale start 2>/dev/null || true

    sleep 3

    if pidof tailscaled >/dev/null 2>&1; then
        echo "[INFO]: Tailscale service started"
        # Service verified: clean up the rollback backup kept by the tight path
        # and release the cancel trap
        if [ -n "$BINARY_ROLLBACK_FILE" ] && [ -f "$BINARY_ROLLBACK_FILE" ]; then
            rm -f "$BINARY_ROLLBACK_FILE"
            BINARY_ROLLBACK_FILE=""
            BINARY_TIGHT_PATH=""
            trap - TERM INT
        fi
    else
        # Service failed to start: restore the old program if the tight path kept a backup
        if [ -n "$BINARY_ROLLBACK_FILE" ] && [ -f "$BINARY_ROLLBACK_FILE" ]; then
            echo "[WARNING]: The new program failed to start, rolling back the old one..."
            # Clear any procd-respawned instance/process and remove the new
            # file to free space, or the rollback copy may fail to fit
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
                    echo "[INFO]: Old program restored, service running again"
                else
                    echo "[WARNING]: Service still not running after rollback, run manually: /etc/init.d/tailscale restart"
                fi
            else
                rm -f "${file_path}.new"
                echo "[WARNING]: Rollback placement failed, restore manually: cp $BINARY_ROLLBACK_FILE $file_path"
            fi
        fi
        echo "[WARNING]: Tailscale service failed to start, run manually: /etc/init.d/tailscale restart"
        exit 1
    fi

    sleep 2
    check_tailscale_install_status

    if [ "$TAILSCALE_INSTALL_STATUS" = "binary" ] && [ "$IS_TAILSCALE_INSTALLED" = "true" ]; then
        if [ "$silent_install" != "true" ]; then
            echo "[INFO]: Tailscale service startup complete"
            echo ""
            echo "┌─ Tailscale installation & service startup complete!!!"
            echo "│"
            echo "│ Install path: ${install_path}"
            echo "│ You can now start using it as you wish!"
            echo "│ Direct startup: tailscale up"
            echo "│ If any problems occur after installation, you can"
            echo "│ report at: ${REPO_URL}/issues"
            echo "│ Provide feedback. Thank you for using! /<3"
            echo "└─"
            echo ""
            echo "[INFO]: Re-initializing script, please wait..."
            init "" "false"
        fi
    else
        echo "[ERROR]: Binary installation failed, please check installation logs"
        exit 1
    fi
}

# Function: Switch from Temporary to Binary Installation
temp_to_binary() {
    binary_install "true"
}

# Function: Switch from Persistent to Binary Installation
persistent_to_binary() {
    binary_install "true"
}

# Function: Switch from Binary to Persistent Installation
binary_to_persistent() {
    persistent_install "true"
}

# Function: Switch from Binary to Temporary Installation
binary_to_temp() {
    temp_install "true"
}

# ──────────────────────────────────────────────
# Cron Auto-Update
# ──────────────────────────────────────────────

# Function: version comparison helper (returns 0 if newer)
version_gt() {
    test "$(echo "$@" | tr " " "\n" | sort -V | tail -n 1)" = "$1"
}

# Function: cron update check (called by cron script)
cron_check_update() {
    local old_version="$TAILSCALE_LOCAL_VERSION"
    local new_version="$TAILSCALE_LATEST_VERSION"

    if [ -z "$old_version" ] || [ "$old_version" = "none" ]; then
        echo "[$(date)] TAILSCALE_CRON: no installed version detected, skipping update check" >> "$CRON_LOG"
        return 0
    fi

    if [ -z "$new_version" ]; then
        echo "[$(date)] TAILSCALE_CRON: cannot get remote version, network may be unreachable" >> "$CRON_LOG"
        return 0
    fi

    echo "[$(date)] TAILSCALE_CRON: local=$old_version, remote=$new_version" >> "$CRON_LOG"

    if [ "$old_version" = "$new_version" ]; then
        echo "[$(date)] TAILSCALE_CRON: already up to date" >> "$CRON_LOG"
        return 0
    fi

    if version_gt "$new_version" "$old_version"; then
        echo "[$(date)] TAILSCALE_CRON: new version $new_version found (current $old_version)" >> "$CRON_LOG"

        # Safety check: skip update if tailscale has active peers
        local active_peers=0
        # Only count genuinely active peers (idle is not "in use"); grep -c prints
        # 0 and exits non-zero when nothing matches, guard against a "0\n0" value
        active_peers=$(tailscale status 2>/dev/null | grep -cw 'active' || true)
        [ -z "$active_peers" ] && active_peers=0
        if [ "$active_peers" -gt 0 ] 2>/dev/null; then
            echo "[$(date)] TAILSCALE_CRON: ${active_peers} active peers, skipping update to avoid disconnection" >> "$CRON_LOG"
            return 0
        fi

        echo "[$(date)] TAILSCALE_CRON: auto-updating (variant=$TAILSCALE_VARIANT)..." >> "$CRON_LOG"
        # cron has no interactive SSH session; no background guard needed
        export TS_NO_DAEMON=true
        local update_rc=0
        if [ "$TAILSCALE_VARIANT" = "full" ] && [ "$TAILSCALE_INSTALL_STATUS" != "persistent" ]; then
            echo "[$(date)] TAILSCALE_CRON: error - full variant requires persistent install, cannot auto-update mode=$TAILSCALE_INSTALL_STATUS" >> "$CRON_LOG"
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
            echo "[$(date)] TAILSCALE_CRON: update complete (mode=$TAILSCALE_INSTALL_STATUS, variant=$TAILSCALE_VARIANT)" >> "$CRON_LOG"
        else
            echo "[$(date)] TAILSCALE_CRON: update failed (rc=$update_rc, mode=$TAILSCALE_INSTALL_STATUS, variant=$TAILSCALE_VARIANT)" >> "$CRON_LOG"
        fi
        return "$update_rc"
    fi
}

# Function: generate cron check script
generate_cron_script() {
    cat > "$CRON_SCRIPT" << 'CRONEOF'
#!/bin/sh
# Tailscale auto-update check script - generated by install.sh
# Called by crond periodically

# Only trust root-owned paths: files in world-writable dirs like /tmp or /mnt
# could be replaced by a local user and then run as root by crond
SCRIPT_CANDIDATES="/usr/sbin/tailscale-install.sh /usr/sbin/install.sh"

for script in $SCRIPT_CANDIDATES; do
    if [ -f "$script" ]; then
        sh "$script" --cron-check
        exit $?
    fi
done

LOG="/var/log/tailscale-update.log"
echo "[$(date)] TAILSCALE_CRON: ERROR - install.sh not found" >> "$LOG"
exit 1
CRONEOF
    chmod +x "$CRON_SCRIPT"
}

# Function: setup crontab
cron_setup() {
    local interval="${1:-daily}"
    local specific_hour=""
    local specific_min=""

    generate_cron_script

    # Pin the current script to a root-owned path for cron: a script in a
    # world-writable directory could be replaced by a local user and run as root
    if [ -f "$0" ] && cp "$0" /usr/sbin/tailscale-install.sh 2>/dev/null; then
        chmod 755 /usr/sbin/tailscale-install.sh 2>/dev/null || true
    fi

    local cron_time=""
    case "$interval" in
        hourly)    cron_time="0 * * * *" ;;
        daily)     cron_time="0 4 * * *" ;;
        weekly)    cron_time="0 4 * * 0" ;;
        monthly)   cron_time="0 4 1 * *" ;;
        *h)
            # Hour interval, e.g. 6h -> 0 */6 * * * (never */360: the minute
            # field has no such semantics)
            local hours="${interval%h}"
            if echo "$hours" | grep -q '^[0-9]\+$' && [ "$hours" -ge 1 ] && [ "$hours" -le 23 ] 2>/dev/null; then
                cron_time="0 */${hours} * * *"
            else
                echo "[WARNING]: Invalid hour interval '$interval', using default 4:00"
                cron_time="0 4 * * *"
            fi
            ;;
        *min)
            # Minute interval, e.g. 30min -> */30 * * * *
            local mins="${interval%min}"
            if echo "$mins" | grep -q '^[0-9]\+$' && [ "$mins" -ge 1 ] && [ "$mins" -le 59 ] 2>/dev/null; then
                cron_time="*/${mins} * * * *"
            else
                echo "[WARNING]: Invalid minute interval '$interval', using default 4:00"
                cron_time="0 4 * * *"
            fi
            ;;
        *:*)
            local hour="${interval%%:*}"
            local min="${interval##*:}"
            # Strip leading zeros (BusyBox ash compatible)
            hour="$(echo "$hour" | sed 's/^0*//')"
            min="$(echo "$min" | sed 's/^0*//')"
            [ -z "$hour" ] && hour="0"
            [ -z "$min" ] && min="0"
            if [ "$hour" -ge 0 ] && [ "$hour" -le 23 ] && [ "$min" -ge 0 ] && [ "$min" -le 59 ] 2>/dev/null; then
                cron_time="${min} ${hour} * * *"
                specific_hour="$hour"
                specific_min="$min"
                echo "[INFO]: Parsed specific time: ${hour}:${min}"
            else
                echo "[WARNING]: Invalid time format '$interval', using default 4:00"
                cron_time="0 4 * * *"
            fi
            ;;
        *)
            # Plain number: treat as minutes
            if echo "$interval" | grep -q '^[0-9]\+$' && [ "$interval" -ge 1 ] && [ "$interval" -le 59 ] 2>/dev/null; then
                cron_time="*/${interval} * * * *"
            else
                echo "[ERROR]: unknown interval '$interval', using daily"
                cron_time="0 4 * * *"
            fi
            ;;
    esac

    # The marker must follow the command: BusyBox crond treats everything after
    # an inline '#' as a comment, so a marker in front would blank the command
    local cron_line="${cron_time} ${CRON_SCRIPT} >/dev/null 2>&1 ${CRON_ID}"

    if grep -q "$CRON_ID" /etc/crontabs/root 2>/dev/null; then
        sed -i "/$CRON_ID/d" /etc/crontabs/root 2>/dev/null
        echo "[INFO]: removed old cron entry"
    fi

    echo "$cron_line" >> /etc/crontabs/root 2>/dev/null || {
        echo "[ERROR]: cannot write to /etc/crontabs/root, check permissions"
        return 1
    }

    if ! pgrep crond >/dev/null 2>&1; then
        /etc/init.d/cron start 2>/dev/null || crond -b 2>/dev/null || true
    fi

    echo "[INFO]: cron auto-update configured (interval: $interval)"
    echo "[INFO]: script: $CRON_SCRIPT"
    echo "[INFO]: log: $CRON_LOG"
    echo "[INFO]: entry: $cron_line"
}

# Function: remove cron
cron_remove() {
    if grep -q "$CRON_ID" /etc/crontabs/root 2>/dev/null; then
        sed -i "/$CRON_ID/d" /etc/crontabs/root 2>/dev/null
        echo "[INFO]: cron auto-update removed"
    else
        echo "[INFO]: no cron auto-update entry found"
    fi
    rm -f "$CRON_SCRIPT" /usr/sbin/tailscale-install.sh 2>/dev/null || true
}

# Function: show cron status
cron_status() {
    echo "╔═══════════════════ Cron Auto-Update ═══════════════════╗"
    if grep -q "$CRON_ID" /etc/crontabs/root 2>/dev/null; then
        local entry
        entry=$(grep "$CRON_ID" /etc/crontabs/root)
        echo "  Status: enabled"
        echo "  Entry: $entry"
        echo "  Script: $CRON_SCRIPT"
        echo "  Log: $CRON_LOG"
        if [ -f "$CRON_LOG" ]; then
            echo "  Recent log:"
            tail -5 "$CRON_LOG" 2>/dev/null | sed 's/^/    /'
        fi
    else
        echo "  Status: not configured"
    fi
    echo "  Note: cron will auto-update tailscale using current install mode"
    echo "╚═══════════════════════════════════════════════════════╝"
}

# Cron menu helper functions
cron_setup_6h() {
    cron_setup "6h"
}
cron_setup_daily() {
    cron_setup "daily"
}
cron_setup_custom() {
    echo ""
    echo "┌─ Set Daily Check Time"
    echo "│"
    echo "│ Enter time in 24h format (HH:MM)"
    echo "│ Example: 05:00 (5am), 22:30 (10:30pm)"
    echo "│ Leave empty for default 04:00"
    echo "│"
    echo "│ Choose off-peak hours to avoid update disconnection"
    echo "└─"
    echo ""
    read -p "Time (HH:MM, empty=04:00): " custom_time
    if [ -z "$custom_time" ]; then
        cron_setup "daily"
    else
        cron_setup "$custom_time"
    fi
}

# Menu-based binary install (with path prompt)
binary_install_menu() {
    echo ""
    echo "┌─ Binary Install Path"
    echo "│"
    echo "│ Enter install path (e.g., /mnt/sda1/tailscale)"
    echo "│ Leave empty for default: /usr/sbin"
    echo "│"
    echo "└─"
    echo ""
    read -p "Install path (empty=default): " input_path
    if [ -n "$input_path" ]; then
        # Convert to absolute path
        input_path="${input_path%/}"
        if ! echo "$input_path" | grep -q "^/"; then
            input_path="$(cd "$(pwd)" 2>/dev/null; pwd)/${input_path}"
            echo "[INFO]: Converted to absolute path: ${input_path}"
        fi
        CUSTOM_INSTALL_PATH="$input_path"
        BINARY_INSTALL_PATH="$input_path"
        echo "[INFO]: Using custom path: $input_path"
    else
        CUSTOM_INSTALL_PATH=""
        echo "[INFO]: Using default path: /usr/sbin"
    fi
    echo ""
    binary_install
}

# Function: Downloader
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

    echo "[INFO]: Starting tailscale package file download: $target_file"

    for attempt_times in $attempt_range; do
        echo "[INFO]: Download attempt $attempt_times/3"
        if ! wget -cO "$file_path" "${TAILSCALE_URL}/${DEVICE_TARGET}/$target_file"; then
            if [ "$attempt_times" == "3" ]; then
                echo "[ERROR]: $target_file failed to download three times, possible causes: network connection issues"
                echo "[ERROR]: Please check the network connection and run the script again"
                sleep 3
                rm -f "$file_path" "$sha_file"
                exit 1
            fi
            echo "[INFO]: Download failed, preparing to retry..."
            continue
        fi

        echo "[INFO]: Downloading checksum file..."
        if [ "$PACKAGE_MANAGER" = "opkg" ]; then
            wget -cO "$sha_file" --timeout="$attempt_timeout" "${TAILSCALE_URL}/${DEVICE_TARGET}/ipk.sha256"
        elif [ "$PACKAGE_MANAGER" = "apk" ]; then
            wget -cO "$sha_file" --timeout="$attempt_timeout" "${TAILSCALE_URL}/${DEVICE_TARGET}/apk.sha256"
        fi

        printf '%s' "$(cat "$sha_file" | tr -d '\n\r')" > "$sha_file"

        printf '  %s\n' "$file_path" >> "$sha_file"

        echo "[INFO]: Verifying file integrity..."
        if [ ! -s "$sha_file" ] || ! sha256sum -c "$sha_file" >/dev/null 2>&1; then
            if [ "$attempt_times" == "3" ]; then
                echo "[ERROR]: Tailscale file failed to download three times, possible causes: file corruption or unstable network"
                echo "[ERROR]: Please check the network and run the script again"
                sleep 3
                rm -f "$file_path" "$sha_file"
                exit 1
            else
                echo "[INFO]: Tailscale file verification failed, attempting to re-download..."
                rm -f "$file_path" "$sha_file"
                sleep 3
            fi
        else
            echo "[INFO]: Tailscale file verification passed!"
            rm -f "$sha_file"
            break
        fi
    done
}

# Function: Tailscale Service Stopper
tailscale_stoper() {
    echo ""
    echo "[INFO]: Stopping tailscale service..."
    if [ "$TAILSCALE_INSTALL_STATUS" = "temp" ]; then
        echo "[INFO]: Detected temporary installation mode"
        /etc/init.d/tailscale stop
        echo "[INFO]: Executing tailscale down..."
        /tmp/tailscale down --accept-risk=lose-ssh
        echo "[INFO]: Executing tailscale logout..."
        /tmp/tailscale logout
        echo "[INFO]: Disabling tailscale auto-start..."
        /etc/init.d/tailscale disable
    elif [ "$TAILSCALE_INSTALL_STATUS" = "persistent" ]; then
        echo "[INFO]: Detected persistent installation mode"
        /etc/init.d/tailscale stop
        echo "[INFO]: Executing tailscale down..."
        /usr/sbin/tailscale down --accept-risk=lose-ssh
        echo "[INFO]: Executing tailscale logout..."
        /usr/sbin/tailscale logout
        echo "[INFO]: Disabling tailscale auto-start..."
        /etc/init.d/tailscale disable
    elif [ "$TAILSCALE_INSTALL_STATUS" = "binary" ]; then
        echo "[INFO]: Detected binary installation mode"
        /etc/init.d/tailscale stop 2>/dev/null || true
        echo "[INFO]: Executing tailscale down..."
        /usr/sbin/tailscale down --accept-risk=lose-ssh 2>/dev/null || true
        echo "[INFO]: Executing tailscale logout..."
        /usr/sbin/tailscale logout 2>/dev/null || true
        echo "[INFO]: Disabling tailscale auto-start..."
        /etc/init.d/tailscale disable 2>/dev/null || true
    else
        echo "[INFO]: Unknown installation state, trying to stop the running service..."
        /etc/init.d/tailscale stop 2>/dev/null || true
        killall tailscaled 2>/dev/null || true
    fi
    echo "[INFO]: Tailscale service stop complete"
    echo ""
}

# Function: Initialize
init() {
    local show_init_progress_bar=$1

    local functions="check_package_manager check_device_target check_tailscale_install_status auto_select_installed_variant check_device_memory check_device_storage get_tailscale_info"
    local function_count=7
    local total=$function_count
    local progress=0

    if [ "$show_init_progress_bar" != "false" ]; then
        echo ""

        printf "\r[INFO] Initializing: [%-50s] %3d%%" "$(printf '='%.0s $(seq 1 "$progress"))" "$((progress * 2))"

        for function in $functions; do
            eval "$function"
            progress=$((progress + 1))
            percent=$((progress * 100 / function_count))
            bars=$((percent / 2))
            printf "\r[INFO] Initializing: [%-50s] %3d%%" "$(printf '=%.0s' $(seq 1 "$bars"))" "$percent"
        done

        printf "\r[INFO]   Complete  : [%-50s] %3d%%" "$(printf '='%.0s $(seq 1 "$bars"))" "$percent"
    else
        for function in $functions; do
            eval "$function"
        done
    fi
    echo ""
}

# Function: Exit
script_exit() {
    echo ""
    echo "┌─ THANKS!!! Thank you for your trust and use!!!"
    echo "│"
    echo "│ If this script helps you, you can give a Star to"
    echo "│ support me!"
    echo "│ $REPO_URL/"
    echo "│ If any problems occur after installation, you can"
    echo "│ report at: $REPO_URL/issues"
    echo "│ Provide feedback. Thank you for using! /<3"
    echo "└─"
    exit 0
}


# Function: Show Basic Information
show_info() {
    echo "╔═════════════════════ BASIC INFORMATION ═════════════════════╗"

    echo "   Device Information:"
    echo "     - Current Device TARGET: [${DEVICE_TARGET}]"
    echo "     - Available / Total Storage Space: ($DEVICE_STORAGE_AVAILABLE / $DEVICE_STORAGE_TOTAL) M"
    echo "     - Available / Total Memory: ($DEVICE_MEM_FREE / $DEVICE_MEM_TOTAL) M"
    echo "   "

    echo "   Local Tailscale Information:"
    if [ "$IS_TAILSCALE_INSTALLED" = "true" ]; then
        echo "     - Installation Status: Installed"
        if [ "$TAILSCALE_INSTALL_STATUS" = "temp" ]; then
            echo "     - Installation Mode: Temporary Installation"
            echo "     - Binary Path: /tmp"
        elif [ "$TAILSCALE_INSTALL_STATUS" = "persistent" ]; then
            echo "     - Installation Mode: Persistent Installation"
            echo "     - Binary Path: /usr/sbin"
        elif [ "$TAILSCALE_INSTALL_STATUS" = "binary" ]; then
            local binary_info_path="/usr/sbin"
            if [ -f "$TAILSCALE_MODE_MARKER" ]; then
                binary_info_path=$(cat "$TAILSCALE_MODE_MARKER" 2>/dev/null | cut -d':' -f2)
            fi
            echo "     - Installation Mode: Binary Installation"
            echo "     - Binary Path: ${binary_info_path}"
        fi
        echo "     - Version: $TAILSCALE_LOCAL_VERSION"
        echo "     - Variant: ${TAILSCALE_LOCAL_VARIANT:-Unknown}"
    elif [ "$TAILSCALE_INSTALL_STATUS" = "unknown" ]; then
        echo "     - Installation Status: Abnormal"
        echo "     - Installation Mode: Unknown (tailscale file exists, but tailscale runs abnormally)"
        echo "     - Version: Unknown"
    else
        echo "     - Installation Status: Not Installed"
        echo "     - Installation Mode: Not Installed"
        echo "     - Version: Not Installed"

    fi

    echo "   "
    echo "   Latest Tailscale Information:"
    echo "     - Target Variant: $TAILSCALE_VARIANT"
    echo "     - Version: $TAILSCALE_LATEST_VERSION"
    if [ "$TAILSCALE_VARIANT" = "full" ]; then
        echo "     - Installed Footprint: ~27-30 M (~11 M download)"
    else
        echo "     - File Size: $TAILSCALE_FILE_SIZE M"
    fi
    if [ "$IS_TAILSCALE_INSTALLED" = "true" ]; then
        if [ "$TAILSCALE_LATEST_VERSION" != "$TAILSCALE_LOCAL_VERSION" ]; then
            echo "     - New version available, you can choose to update"
        elif [ -n "$TAILSCALE_LOCAL_VARIANT" ] && [ "$TAILSCALE_LOCAL_VARIANT" != "$TAILSCALE_VARIANT" ]; then
            echo "     - Target variant ($TAILSCALE_VARIANT) differs from installed ($TAILSCALE_LOCAL_VARIANT); update to switch"
        else
            echo "     - Already the latest version"
        fi
    fi

    echo "   "
    echo "   Tips:"
    if [ "$TAILSCALE_PERSISTENT_INSTALLABLE" = "true" ]; then
        echo "     - Persistent Installation: Available"
    else
        echo "     - Persistent Installation: Not Available"
    fi
    if [ "$TAILSCALE_VARIANT" = "full" ]; then
        echo "     - Temporary Installation: Not Available (Full is package-only)"
        echo "     - Binary Installation: Not Available (Full is package-only)"
    else
        if [ "$TAILSCALE_TEMP_INSTALLABLE" = "true" ]; then
            echo "     - Temporary Installation: Available"
        else
            echo "     - Temporary Installation: Not Available"
        fi
        if [ "$TAILSCALE_BINARY_INSTALLABLE" = "true" ] || [ -n "$PACKAGE_MANAGER" ]; then
            echo "     - Binary Installation: Available"
        else
            echo "     - Binary Installation: Available (deps may need manual install)"
        fi
    fi
    if [ "$DEVICE_MEM_FREE" -lt 60 ]; then
        echo "     - Device available memory too low, Tailscale may: Unable to run normally"
        if [ "$TAILSCALE_VARIANT" = "standard" ]; then
            echo "     - Tip: Consider switching to tiny (low RAM) or full (if flash >= 35M)"
        fi
    elif [ "$DEVICE_MEM_FREE" -lt 120 ]; then
        echo "     - Device available memory low, Tailscale may: Run sluggishly"
    fi

    echo "╚═════════════════════ BASIC INFORMATION ═════════════════════╝"
}


# Function: Select Build Variant Menu
select_variant_menu() {
    echo ""
    echo "┌────────────────── Select Build Variant ──────────────────┐"
    echo "│ Current target variant: ${TAILSCALE_VARIANT}"
    echo "│   1). standard  Default (UPX, ~7.6M installed, full features)"
    echo "│   2). tiny      Low Memory (UPX, ~4.7M installed, core routing)"
    echo "│   3). full      Uncompressed (No UPX, ~27-30M installed, lowest RAM, pkg-only)"
    echo "└──────────────────────────────────────────────────────────┘"
    echo ""
    read -r -p "Select variant (1-3, Enter to cancel): " v_choice
    v_choice="$(trim_input "$v_choice")"
    local new_variant=""
    case "$v_choice" in
        1) new_variant="standard" ;;
        2) new_variant="tiny" ;;
        3) new_variant="full" ;;
        "")
            echo "[INFO]: Cancelled variant selection"
            return 0
            ;;
        *)
            echo "[WARNING]: Invalid choice '$v_choice'"
            return 1
            ;;
    esac
    if [ "$new_variant" = "$TAILSCALE_VARIANT" ]; then
        echo "[INFO]: Already on $TAILSCALE_VARIANT"
        return 0
    fi
    local old_variant="$TAILSCALE_VARIANT"
    local old_explicit="$VARIANT_EXPLICIT"
    set_variant "$new_variant" || return 1
    local probe_ver
    probe_ver=$(wget -qO- --timeout=10 "${TAILSCALE_URL}/${DEVICE_TARGET}/version" 2>/dev/null | tr -d ' \n\r')
    case "$probe_ver" in
        ''|*[!0-9A-Za-z.-]*)
            echo "[WARNING]: Target variant $new_variant feed is unreachable, rolling back to $old_variant"
            set_variant "$old_variant"
            VARIANT_EXPLICIT="$old_explicit"
            return 1
            ;;
    esac
    VARIANT_EXPLICIT="true"
    echo "[INFO]: Target variant switched to: $TAILSCALE_VARIANT (${ACTIVE_REPO})"
    get_tailscale_info
    show_info
}

option_menu() {
    # Display menu and get user input
    while true; do
        local menu_items=""
        local menu_operations=""
        local option_index=1

        menu_items="$option_index).Show-Basic-Information"
        menu_operations="show_info"
        option_index=$((option_index + 1))

        menu_items="$menu_items $option_index).Switch-Variant(current:${TAILSCALE_VARIANT})"
        menu_operations="$menu_operations select_variant_menu"
        option_index=$((option_index + 1))

        if [ "$IS_TAILSCALE_INSTALLED" = "true" ]; then
            if [ "$TAILSCALE_VARIANT" = "full" ] && [ "$TAILSCALE_PERSISTENT_INSTALLABLE" != "true" ]; then
                :
            elif [ -n "$TAILSCALE_LOCAL_VARIANT" ] && [ "$TAILSCALE_LOCAL_VARIANT" != "$TAILSCALE_VARIANT" ]; then
                menu_items="$menu_items $option_index).Update/Switch-to-${TAILSCALE_VARIANT}"
                menu_operations="$menu_operations update"
                option_index=$((option_index + 1))
            elif [ "$TAILSCALE_LATEST_VERSION" != "$TAILSCALE_LOCAL_VERSION" ]; then
                menu_items="$menu_items $option_index).Update"
                menu_operations="$menu_operations update"
                option_index=$((option_index + 1))
            fi
        fi

        if [ "$IS_TAILSCALE_INSTALLED" = "true" ]; then
            menu_items="$menu_items $option_index).Uninstall"
            menu_operations="$menu_operations remove"
            option_index=$((option_index + 1))
        fi

        if [ "$FOUND_TAILSCALE_FILE" = "true" ] && [ "$TAILSCALE_INSTALL_STATUS" = "unknown" ]; then
            menu_items="$menu_items $option_index).Delete-Residual-Files-(Found-tailscale-file-but-tailscale-runs-abnormally)"
            menu_operations="$menu_operations remove_unknown_file"
            option_index=$((option_index + 1))
        fi

        if [ "$TAILSCALE_INSTALL_STATUS" = "temp" ] && [ "$TAILSCALE_PERSISTENT_INSTALLABLE" = "true" ]; then
            menu_items="$menu_items $option_index).Switch-to-Persistent-Installation"
            menu_operations="$menu_operations temp_to_persistent"
            option_index=$((option_index + 1))
        fi

        if [ "$IS_TAILSCALE_INSTALLED" = "false" ] && [ "$TAILSCALE_PERSISTENT_INSTALLABLE" = "true" ]; then
            menu_items="$menu_items $option_index).Persistent-Installation"
            menu_operations="$menu_operations persistent_install"
            option_index=$((option_index + 1))
        fi

        if [ "$TAILSCALE_INSTALL_STATUS" = "persistent" ] && [ "$TAILSCALE_VARIANT" != "full" ]; then
            menu_items="$menu_items $option_index).Switch-to-Temporary-Installation"
            menu_operations="$menu_operations persistent_to_temp"
            option_index=$((option_index + 1))
        fi

        if [ "$IS_TAILSCALE_INSTALLED" = "false" ] && [ "$TAILSCALE_VARIANT" != "full" ]; then
            menu_items="$menu_items $option_index).Temporary-Installation"
            menu_operations="$menu_operations temp_install"
            option_index=$((option_index + 1))
        fi

        # Binary install options
        if { [ "$TAILSCALE_INSTALL_STATUS" = "temp" ] || [ "$TAILSCALE_INSTALL_STATUS" = "persistent" ]; } && [ "$TAILSCALE_VARIANT" != "full" ]; then
            menu_items="$menu_items $option_index).Switch-to-Binary-Installation"
            menu_operations="$menu_operations ${TAILSCALE_INSTALL_STATUS}_to_binary"
            option_index=$((option_index + 1))
        fi

        if [ "$IS_TAILSCALE_INSTALLED" = "false" ] && [ "$TAILSCALE_VARIANT" != "full" ]; then
            menu_items="$menu_items $option_index).Binary-Installation"
            menu_operations="$menu_operations binary_install_menu"
            option_index=$((option_index + 1))
        fi

        if [ "$TAILSCALE_INSTALL_STATUS" = "binary" ]; then
            if [ "$TAILSCALE_PERSISTENT_INSTALLABLE" = "true" ]; then
                menu_items="$menu_items $option_index).Switch-to-Persistent-Installation"
                menu_operations="$menu_operations binary_to_persistent"
                option_index=$((option_index + 1))
            fi
            if [ "$TAILSCALE_VARIANT" != "full" ]; then
                menu_items="$menu_items $option_index).Switch-to-Temporary-Installation"
                menu_operations="$menu_operations binary_to_temp"
                option_index=$((option_index + 1))
            fi
        fi

        # Cron auto-update options
        if [ "$IS_TAILSCALE_INSTALLED" = "true" ]; then
            if grep -q "$CRON_ID" /etc/crontabs/root 2>/dev/null; then
                menu_items="$menu_items $option_index).Cron-Status"
                menu_operations="$menu_operations cron_status"
                option_index=$((option_index + 1))
                menu_items="$menu_items $option_index).Remove-Cron-Auto-Update"
                menu_operations="$menu_operations cron_remove"
                option_index=$((option_index + 1))
            else
                menu_items="$menu_items $option_index).Setup-Cron-Auto-Update(6h)"
                menu_operations="$menu_operations cron_setup_6h"
                option_index=$((option_index + 1))
                menu_items="$menu_items $option_index).Setup-Cron-Auto-Update(daily)"
                menu_operations="$menu_operations cron_setup_daily"
                option_index=$((option_index + 1))
                menu_items="$menu_items $option_index).Setup-Cron-Auto-Update(custom-time)"
                menu_operations="$menu_operations cron_setup_custom"
                option_index=$((option_index + 1))
            fi
        fi

        menu_items="$menu_items $option_index).Exit"
        menu_operations="$menu_operations exit"

        echo ""
        echo "┌───────────────────────── MENU ─────────────────────────┐"

        # Traverse option list, dynamically generate menu
        for item in $menu_items; do
            echo "│       $item"
        done
        echo ""

        read -r -p "│ Please enter option (1 ~ $option_index): " choice
        choice="$(trim_input "$choice")"
        echo ""
        echo ""

        # Determine if input is legal (require digits first so an empty
        # or letter input cannot trigger a test error)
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
            echo "[WARNING]: Invalid option, please try again!"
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

# Read Parameters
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
next_is_path=false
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
        # This parameter is handled in the next iteration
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
        # This parameter is handled in the next iteration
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
    *)
        # Check if it's a value for --install-path, --mode, --bin-install, or --cron-setup
        if [ "$prev_arg" = "--install-path" ]; then
            CUSTOM_INSTALL_PATH="$arg"
            BINARY_INSTALL_PATH="$arg"
        elif [ "$prev_arg" = "--cron-setup" ]; then
            CRON_SETUP_INTERVAL="$arg"
        elif [ "$prev_arg" = "--mode" ]; then
            case "$arg" in
                persistent) PERSISTENT_INSTALL="true" ;;
                temp|tmp)   TMP_INSTALL="true" ;;
                binary)     BIN_INSTALL="true" ;;
                *)
                    echo "[ERROR]: Invalid mode '$arg'. Use: persistent, temp, or binary"
                    exit 1
                    ;;
            esac
            next_is_path=true
        elif [ "$prev_arg" = "--bin-install" ]; then
            # --bin-install accepts optional path argument
            CUSTOM_INSTALL_PATH="$arg"
            BINARY_INSTALL_PATH="$arg"
            BIN_INSTALL="true"
        elif [ "$next_is_path" = "true" ]; then
            if [ -n "$arg" ] && ! echo "$arg" | grep -q "^-"; then
                CUSTOM_INSTALL_PATH="$arg"
                BINARY_INSTALL_PATH="$arg"
            fi
            next_is_path=false
        else
            echo "[ERROR]: Unknown argument: $arg"
            show_help
            exit 1
        fi
        ;;
    esac
    prev_arg="$arg"
done

# Main Program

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
    echo "[ERROR]: Full variant provides .ipk/.apk packages only; --temp-install / --bin-install / --download-only are not supported (use --persistent-install or --variant standard / tiny)" >&2
    exit 1
fi

# Install modes are mutually exclusive
_mode_count=0
[ "$TMP_INSTALL" = "true" ] && _mode_count=$((_mode_count + 1))
[ "$PERSISTENT_INSTALL" = "true" ] && _mode_count=$((_mode_count + 1))
[ "$BIN_INSTALL" = "true" ] && _mode_count=$((_mode_count + 1))
if [ "$_mode_count" -gt 1 ]; then
    echo "[ERROR]: Install modes are mutually exclusive, pick one: --temp-install / --persistent-install / --bin-install"
    exit 1
fi

if [ "$DOWNLOAD_ONLY" = "true" ]; then
    check_package_manager
    check_device_target
    check_tailscale_install_status
    auto_select_installed_variant
    get_tailscale_info
    temp_download_only
    exit $?
fi

if [ "$TMP_INSTALL" = "true" ]; then
    check_package_manager
    check_device_target
    check_tailscale_install_status
    auto_select_installed_variant
    get_tailscale_info
    if [ "$TAILSCALE_INSTALL_STATUS" = "persistent" ] || [ "$TAILSCALE_INSTALL_STATUS" = "binary" ]; then
        # Same as the menu conversion: run conversion cleanup when switching modes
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
    get_tailscale_info
    if [ "$TAILSCALE_INSTALL_STATUS" = "temp" ] || [ "$TAILSCALE_INSTALL_STATUS" = "binary" ]; then
        # Same as the menu conversion: run conversion cleanup when switching modes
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
    get_tailscale_info
    if [ "$TAILSCALE_INSTALL_STATUS" = "persistent" ] || [ "$TAILSCALE_INSTALL_STATUS" = "temp" ]; then
        # Same as the menu conversion: run conversion cleanup when switching modes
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
        echo "[INFO]: Tailscale is not installed, nothing to uninstall"
    fi
    exit 0
fi

if [ "$CRON_CHECK" = "true" ]; then
    check_package_manager
    check_device_target
    check_tailscale_install_status
    auto_select_installed_variant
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
