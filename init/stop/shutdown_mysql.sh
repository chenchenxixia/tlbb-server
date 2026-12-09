#!/bin/bash
# 适用于容器环境，MySQL root 密码：rt123456

MYSQL_PASS="${MYSQL_ROOT_PASS:-rt123456}"   # 若密码不同，请修改此处

echo ">>> 正在关闭 MySQL (密码: ${MYSQL_PASS}) ..."

# ---------- 方法1：mysqladmin 优雅关闭 ----------
if command -v mysqladmin >/dev/null 2>&1; then
    echo ">>> 尝试 mysqladmin 方式..."
    mysqladmin -u root -p"${MYSQL_PASS}" shutdown 2>/dev/null
    if [ $? -eq 0 ]; then
        echo "✅ MySQL 已通过 mysqladmin 优雅关闭。"
        exit 0
    else
        echo ">>> mysqladmin 失败（可能进程已僵死或权限问题），尝试信号方式..."
    fi
else
    echo ">>> 未找到 mysqladmin 命令，直接使用信号方式..."
fi

# ---------- 方法2：kill -15 安全信号 ----------
PIDS=$(ps aux | grep -v grep | grep -E "mysqld|mysqld_safe" | awk '{print $2}')

if [ -z "$PIDS" ]; then
    echo "⚠️ 未发现运行中的 MySQL 进程，无需关闭。"
    exit 0
fi

echo ">>> 发现进程 PID: $PIDS，发送 SIGTERM 信号..."
for PID in $PIDS; do
    kill -15 $PID
done

# ---------- 等待退出 ----------
echo ">>> 等待 MySQL 退出（最长 30 秒）..."
for i in {1..15}; do
    if ! ps aux | grep -v grep | grep -E "mysqld|mysqld_safe" >/dev/null; then
        echo "✅ MySQL 已成功关闭。"
        exit 0
    fi
    sleep 2
done

echo "❌ 超时：进程仍未退出，请手动检查 (ps aux | grep mysqld)"
exit 1