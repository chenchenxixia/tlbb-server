#!/bin/bash
# ============================================================
# 初始化 /home/tlbb 目录脚本
# 根据 tlbb.tar.gz 和 tlbb 目录的存在状态执行不同操作
# 解压成功后自动执行 /init/run/config_ip/config_ip.py
# ============================================================

# 日志函数
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

# 醒目报错函数（带边框）
error_exit() {
    echo ""
    echo "============================================================"
    echo "  [错误] $1"
    echo "============================================================"
    echo ""
    exit 1
}

# 获取备份序号（递增，从01开始）
get_backup_seq() {
    local base_name="tlbb_$(date +%Y%m%d)"
    local seq=1
    while [ -f "$BAK_DIR/${base_name}_$(printf "%02d" $seq).tar.gz" ]; do
        ((seq++))
    done
    printf "%02d" $seq
}

# 执行配置脚本（如果存在）
run_config_py() {
    local CONFIG_SCRIPT="/init/run/config_ip/config_ip.py"
    if [ -f "$CONFIG_SCRIPT" ]; then
        log "执行 $CONFIG_SCRIPT ..."
        python "$CONFIG_SCRIPT"
        if [ $? -eq 0 ]; then
            log "config_ip.py 执行成功"
        else
            log "警告: config_ip.py 执行失败（退出码 $?）"
        fi
    else
        log "警告: $CONFIG_SCRIPT 不存在，跳过"
    fi
}

# 主逻辑
init_tlbb() {
    TLBB_DIR="/home/tlbb"
    TAR_FILE="/home/tlbb.tar.gz"
    BAK_DIR="/home/bak"

    # 检查 tar 文件和目录是否存在
    local has_tar=false
    local has_dir=false
    [ -f "$TAR_FILE" ] && has_tar=true
    [ -d "$TLBB_DIR" ] && has_dir=true

    log "检测状态: tar文件=$has_tar, 目录=$has_dir"

    # 情况1：有 tar 文件，无目录 -> 直接解压
    if $has_tar && ! $has_dir; then
        log "发现 tlbb.tar.gz，但 /home/tlbb 目录不存在，直接解压..."
        tar zxf "$TAR_FILE" -C /home
        if [ $? -eq 0 ]; then
            log "解压成功"
            mv "$TAR_FILE" "/home/tlbb_ok.tar.gz"
            log "已将 tlbb.tar.gz 重命名为 tlbb_ok.tar.gz"
            # 解压完成后执行配置脚本
            run_config_py
        else
            error_exit "解压 tlbb.tar.gz 失败，请检查文件完整性"
        fi
        return
    fi

    # 情况2：有 tar 文件，有目录 -> 备份、删除、解压、重命名
    if $has_tar && $has_dir; then
        log "发现 tlbb.tar.gz 且 /home/tlbb 目录已存在，执行备份..."

        mkdir -p "$BAK_DIR" || error_exit "无法创建备份目录 $BAK_DIR"

        local seq=$(get_backup_seq)
        local backup_name="tlbb_$(date +%Y%m%d)_${seq}.tar.gz"
        local backup_path="$BAK_DIR/$backup_name"

        log "开始备份当前 tlbb 目录到 $backup_path ..."
        tar czf "$backup_path" -C /home tlbb || error_exit "备份失败"
        log "备份成功"

        log "删除旧 /home/tlbb 目录..."
        rm -rf "$TLBB_DIR" || error_exit "删除目录失败"

        log "解压新的 tlbb.tar.gz 到 /home ..."
        tar zxf "$TAR_FILE" -C /home || error_exit "解压失败"
        log "解压成功"

        mv "$TAR_FILE" "/home/tlbb_ok.tar.gz"
        log "已将 tlbb.tar.gz 重命名为 tlbb_ok.tar.gz"

        # 解压完成后执行配置脚本
        run_config_py
        return
    fi

    # 情况3：无 tar 文件，有目录 -> 不操作，但仍执行配置脚本
    if ! $has_tar && $has_dir; then
        log "无 tlbb.tar.gz 文件，但 /home/tlbb 目录已存在，无需操作"
        # 添加执行配置脚本（满足“除情况四外都执行”的要求）
        run_config_py
        return
    fi

    # 情况4：既无 tar 也无目录 -> 报错退出（不执行配置脚本）
    if ! $has_tar && ! $has_dir; then
        error_exit "缺少 tlbb.tar.gz 文件，请将 tlbb.tar.gz 放置 /home 下"
    fi
}

# 执行
init_tlbb
exit 0