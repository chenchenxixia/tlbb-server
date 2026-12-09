#!/bin/bash

SQL_DIR="/home/mysql"
MYSQL_USER="root"
MYSQL_PASS="${MYSQL_ROOT_PASS:-rt123456}"
MYSQLD="/usr/sbin/mysqld"
FILES=("tlbbdb.sql" "web.sql")

# 检测MySQL是否运行
check_mysql() {
    # 端口检测
    if command -v netstat &>/dev/null; then
        netstat -nlt 2>/dev/null | grep -q ":3306" && return 0
    fi
    if command -v ss &>/dev/null; then
        ss -nlt 2>/dev/null | grep -q ":3306" && return 0
    fi
    # 进程检测
    pgrep -f "$MYSQLD" >/dev/null && return 0
    return 1
}

# 启动MySQL
start_mysql() {
    echo "MySQL未运行，正在启动..."
    nohup "$MYSQLD" --user=mysql > /tmp/mysql.log 2>&1 &
    sleep 3
    for i in {1..20}; do
        if check_mysql; then
            echo "MySQL启动成功"
            return 0
        fi
        sleep 1
    done
    echo "启动失败，请查看 /tmp/mysql.log"
    exit 1
}

# 关闭MySQL
stop_mysql() {
    echo "正在关闭MySQL..."
    mysqladmin -u"$MYSQL_USER" -p"$MYSQL_PASS" shutdown 2>/dev/null
    sleep 2
    if check_mysql; then
        pkill -TERM -f "$MYSQLD" 2>/dev/null
        sleep 2
        if check_mysql; then
            echo "关闭MySQL失败"
            exit 1
        else
            echo "MySQL已强制关闭"
        fi
    else
        echo "MySQL已关闭"
    fi
}

# 检查SQL文件
for f in "${FILES[@]}"; do
    if [ ! -f "$SQL_DIR/$f" ]; then
        echo "错误：文件 $SQL_DIR/$f 不存在"
        exit 1
    fi
done
echo "所有SQL文件检查通过"

# 记录当前MySQL状态
if check_mysql; then
    was_running=true
    echo "MySQL已运行"
else
    was_running=false
    echo "MySQL未运行"
fi

# 如果未运行则启动
if ! $was_running; then
    start_mysql
fi

# 导入数据库
echo "开始导入数据库..."
mysql -u"$MYSQL_USER" -p"$MYSQL_PASS" tlbbdb < "$SQL_DIR/tlbbdb.sql"
if [ $? -eq 0 ]; then
    echo "导入 tlbbdb 成功"
else
    echo "导入 tlbbdb 失败"
    exit 1
fi

mysql -u"$MYSQL_USER" -p"$MYSQL_PASS" web < "$SQL_DIR/web.sql"
if [ $? -eq 0 ]; then
    echo "导入 web 成功"
else
    echo "导入 web 失败"
    exit 1
fi

echo "所有数据库导入完成"

# 如果备份前未运行则关闭
if ! $was_running; then
    stop_mysql
else
    echo "MySQL保持运行（导入前已运行）"
fi

echo "导入流程结束"