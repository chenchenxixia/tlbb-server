#!/bin/bash

BACKUP_DIR="/home/bak"
MYSQL_USER="root"
MYSQL_PASS="${MYSQL_ROOT_PASS:-rt123456}"
MYSQLD="/usr/sbin/mysqld"
DATABASES=("tlbbdb" "web")

# 检测MySQL是否运行（检测3306端口）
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

# 启动MySQL
start_mysql() {
    echo "启动MySQL..."
    nohup /usr/sbin/mysqld --user=mysql > /tmp/mysql.log 2>&1 &
    sleep 5
    # 简单等待端口出现，最多等20秒
    for i in {1..20}; do
        if check_mysql; then
            echo "MySQL启动成功"
            return 0
        fi
        sleep 1
    done
    echo "MySQL启动失败，请检查 /tmp/mysql.log"
    exit 1
}

# 关闭MySQL
stop_mysql() {
    echo "关闭MySQL..."
    mysqladmin -u"$MYSQL_USER" -p"$MYSQL_PASS" shutdown 2>/dev/null
    sleep 2
    if ! check_mysql; then
        echo "MySQL已关闭"
    else
        echo "MySQL关闭失败，尝试强制终止..."
        pkill -TERM -f "$MYSQLD" 2>/dev/null
        sleep 2
        if ! check_mysql; then
            echo "MySQL已强制关闭"
        else
            echo "无法关闭MySQL"
            exit 1
        fi
    fi
}

# 获取备份序号（同一天同一库递增）
get_seq() {
    local db=$1
    local today=$(date +%Y%m%d)
    local max=0
    for f in "$BACKUP_DIR"/${db}_${today}_*.sql; do
        [ -f "$f" ] || continue
        base=$(basename "$f" .sql)
        num=${base##*_}
        [ "$num" -gt "$max" ] 2>/dev/null && max=$num
    done
    seq=$((max + 1))
    printf "%02d" $seq
}

# 主流程
echo "=== MySQL备份开始 ==="

# 1. 创建备份目录
mkdir -p "$BACKUP_DIR" || { echo "创建备份目录失败"; exit 1; }

# 2. 记录当前MySQL状态
if check_mysql; then
    mysql_running=true
    echo "MySQL当前已运行"
else
    mysql_running=false
    echo "MySQL当前未运行"
fi

# 3. 如果未运行则启动
if ! $mysql_running; then
    start_mysql
fi

# 4. 检查mysqldump
if ! command -v mysqldump &>/dev/null; then
    echo "mysqldump命令不存在"
    exit 1
fi

# 5. 备份数据库
for db in "${DATABASES[@]}"; do
    seq=$(get_seq "$db")
    filename="${db}_$(date +%Y%m%d)_${seq}.sql"
    filepath="$BACKUP_DIR/$filename"
    echo "导出 $db 到 $filepath ..."
    mysqldump -u"$MYSQL_USER" -p"$MYSQL_PASS" "$db" > "$filepath" 2>/dev/null
    if [ $? -eq 0 ]; then
        echo "导出 $db 成功"
    else
        echo "导出 $db 失败"
        exit 1
    fi
done

echo "所有数据库备份完成"

# 6. 如果备份前未运行则关闭
if ! $mysql_running; then
    stop_mysql
else
    echo "MySQL保持运行（备份前已运行）"
fi

echo "=== MySQL备份结束 ==="