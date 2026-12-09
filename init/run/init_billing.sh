#!/bin/bash
# ============================================================
# 强制初始化 /home/billing - 直接覆盖目标
# 无论目标是什么，都将其变成目录并从源码复制所有内容
# ============================================================

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

init_billing() {
    local TARGET="/home/billing"
    local SOURCE="/init/run/billing"

    # 检查源目录是否存在
    if [ ! -d "$SOURCE" ]; then
        log "错误：源目录 $SOURCE 不存在，无法初始化"
        return 1
    fi

    # ----- 强制确保目标是一个目录（如果不是则删除并重建） -----
    if [ -e "$TARGET" ] && [ ! -d "$TARGET" ]; then
        log "目标 $TARGET 存在但不是目录（例如文件），现将其删除"
        rm -f "$TARGET"          # 直接删除普通文件
    fi

    # 如果目标还不是目录（不存在或刚被删除），则创建
    if [ ! -d "$TARGET" ]; then
        mkdir -p "$TARGET"
        log "创建目录 $TARGET"
    fi

    # ----- 直接强制复制覆盖（包含隐藏文件）-----
    log "开始强制复制 $SOURCE 内容到 $TARGET（覆盖同名文件）..."
    cp -a "$SOURCE"/. "$TARGET/"   # 使用 /. 确保复制所有文件，包括点文件

    # 同步数据库密码（默认 tlbb1234，可用 MYSQL_TLBBDB_PASS 覆盖）
    if [ -f "$TARGET/config.yaml" ]; then
        sed -i "s/^db_password:.*/db_password: '${MYSQL_TLBBDB_PASS:-tlbb1234}'/" "$TARGET/config.yaml"
    fi

    # 设置目录权限（755 更安全，如需要可改回 777）
    chmod 755 "$TARGET"
    # 确保 billing 可执行（如果存在）
    chmod +x "$TARGET/billing" 2>/dev/null || true

    log "处理完成，$TARGET 已强制更新"
}

init_billing
exit 0