#!/bin/bash
# ============================================================
# 依次执行服务端初始化脚本
# 每个脚本执行完成后输出指定提示，出错则终止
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

# 执行单个脚本的函数
run_script() {
    local script_path="$1"
    local success_msg="$2"

    # 检查文件是否存在
    if [ ! -f "$script_path" ]; then
        error_exit "脚本文件不存在: $script_path"
    fi

    # 检查是否有执行权限，如果没有则使用 bash 执行
    if [ ! -x "$script_path" ]; then
        log "脚本 $script_path 没有执行权限，将使用 bash 执行"
        bash "$script_path"
    else
        "$script_path"
    fi

    local ret=$?
    if [ $ret -ne 0 ]; then
        error_exit "脚本 $script_path 执行失败 (退出码: $ret)"
    fi

    log "$success_msg"
}

# 检测 MySQL 是否运行（端口或进程）
check_mysql() {
    # 先尝试端口检测（支持 netstat 或 ss）
    if command -v netstat &>/dev/null; then
        netstat -nlt 2>/dev/null | grep -q ":3306" && return 0
    fi
    if command -v ss &>/dev/null; then
        ss -nlt 2>/dev/null | grep -q ":3306" && return 0
    fi
    # 如果端口检测都失败，则通过进程判断
    pgrep -f "/usr/sbin/mysqld" >/dev/null && return 0
    return 1
}

# ---------- 主流程 ----------
log "开始执行服务初始化流程..."

# 1. 环境初始化
run_script "/init/run/init_huanjing/init_huanjing.sh" "服务端运行环境启动完毕！"

# 2. billing 初始化
run_script "/init/run/init_billing.sh" "billing程序准备完毕！"

# 3. tlbb 文件初始化
run_script "/init/run/init_tlbb.sh" "tlbb服务端文件准备完毕！"

# 3.5 启动 billing（非交互式路径也保持完整）
if [ -x "/home/billing/billing" ]; then
    if ! pgrep -f "billing up" >/dev/null 2>&1; then
        log "启动 billing ..."
        (cd /home/billing && ./billing up >/dev/null 2>&1 &)
        sleep 3
    fi
fi

# 4. 启动 tlbb 服务（前置检查）
log "检查 MySQL 服务状态..."
if ! check_mysql; then
    error_exit "MySQL 服务未启动，无法启动 tlbb 服务"
fi
log "MySQL 服务已运行"

log "检查 /home/tlbb 目录是否存在..."
if [ ! -d "/home/tlbb" ]; then
    error_exit "/home/tlbb 目录不存在，无法启动 tlbb 服务"
fi
log "/home/tlbb 目录存在"

# 执行第四步
run_script "/home/tlbb/run.sh" "tlbb服务端运行完毕！"

# 所有步骤完成
echo ""
echo "============================================================"
echo "  游戏服务启动完成！"
echo "============================================================"

exit 0