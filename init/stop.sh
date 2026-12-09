#!/bin/bash
# ============================================================
# 依次关闭服务端和 MySQL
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

# ---------- 主流程 ----------
log "开始关闭服务..."

# 1. 关闭 billing
if [ -x "/home/billing/billing" ]; then
    log "关闭 billing ..."
    (cd /home/billing && ./billing stop >/dev/null 2>&1) || true
    pkill -f "/home/billing/billing" 2>/dev/null || true
fi

# 2. 关闭 tlbb 服务端
run_script "/home/tlbb/stop.sh" "tlbb服务端关闭完成！"

# 3. 关闭 MySQL 服务

run_script "/init/stop/shutdown_mysql.sh" "mysql服务关闭完成！"

# 所有服务已关闭
echo ""
echo "============================================================"
echo "  现在可以关闭容器环境了"
echo "============================================================"

exit 0