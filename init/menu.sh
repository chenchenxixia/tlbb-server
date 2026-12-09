#!/bin/bash
# ============================================================
# menu.sh — 天龙服务端一体化管理脚本（修正版，兼容MySQL 5.1.7）
# 整合自 init/ 目录下所有脚本（menu/run/stop/mysql/billing/tlbb/huanjing）
# ============================================================
PATH=/bin:/sbin:/usr/bin:/usr/sbin:/usr/local/bin:/usr/local/sbin:~/bin
export PATH
LANG=en_US.UTF-8

# ===================== 全局变量 =====================
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DATA_DIR="$SCRIPT_DIR/run/init_huanjing/data"
BILLING_SOURCE="$SCRIPT_DIR/run/billing"
CONFIG_IP_DIR="$SCRIPT_DIR/run/config_ip"

MYSQLD="/usr/sbin/mysqld"
MYSQL_DATA="/var/lib/mysql"
MYSQL_USER="root"
MYSQL_PASS="${MYSQL_ROOT_PASS:-rt123456}"
MYSQL_TLBBDB_PASS="${MYSQL_TLBBDB_PASS:-tlbb1234}"
DATABASES=("tlbbdb" "web")
BACKUP_DIR="/home/bak"
SQL_DIR="/home/mysql"
TLBB_DIR="/home/tlbb"
TAR_FILE="/home/tlbb.tar.gz"

# ===================== 通用函数 =====================
log_info() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

error_exit() {
    echo ""
    echo "============================================================"
    echo "  [错误] $1"
    echo "============================================================"
    echo ""
    exit 1
}

# 检测 MySQL 是否运行（兼容多种方式）
check_mysql() {
    if command -v netstat &>/dev/null; then
        netstat -nlt 2>/dev/null | grep -q ":3306" && return 0
    fi
    if command -v ss &>/dev/null; then
        ss -nlt 2>/dev/null | grep -q ":3306" && return 0
    fi
    pgrep -f "/usr/sbin/mysqld" >/dev/null && return 0
    return 1
}

# ===================== MySQL 启停 =====================
start_mysql() {
    log_info "启动 MySQL..."
    if check_mysql; then
        log_info "MySQL 已运行"
        return 0
    fi
    nohup "$MYSQLD" --user=mysql > /tmp/mysql.log 2>&1 &
    sleep 3
    for i in $(seq 1 20); do
        if check_mysql; then
            log_info "MySQL 启动成功"
            return 0
        fi
        sleep 1
    done
    error_exit "MySQL 启动失败，请查看 /tmp/mysql.log"
}

stop_mysql() {
    log_info "关闭 MySQL..."
    if ! check_mysql; then
        log_info "MySQL 未运行"
        return 0
    fi
    # 优雅关闭
    if command -v mysqladmin >/dev/null 2>&1; then
        mysqladmin -u"$MYSQL_USER" -p"$MYSQL_PASS" shutdown 2>/dev/null
        sleep 2
        if ! check_mysql; then
            log_info "MySQL 已优雅关闭"
            return 0
        fi
    fi
    # 信号关闭
    local pids
    pids=$(pgrep -f "/usr/sbin/mysqld" 2>/dev/null)
    if [ -n "$pids" ]; then
        for pid in $pids; do
            kill -15 "$pid" 2>/dev/null
        done
        for i in $(seq 1 15); do
            if ! check_mysql; then
                log_info "MySQL 已关闭"
                return 0
            fi
            sleep 2
        done
    fi
    error_exit "MySQL 关闭超时"
}

# ===================== 环境初始化（整合 init_huanjing.sh + huanjing.sh + setup.sh） =====================
do_env_init() {
    log_info "========== 环境初始化 =========="

    # ---- 如果 mysqld 已存在且数据库已初始化，则仅启动 MySQL 并返回 ----
    if [ -f "$MYSQLD" ] && [ -d "$MYSQL_DATA/mysql" ]; then
        log_info "MySQL 已安装且数据目录存在，直接启动..."
        start_mysql
        log_info "环境初始化完成"
        return 0
    fi

    log_info "未找到完整的 MySQL 安装，执行完整安装..."

    # ---- 清理 MySQL 数据目录 ----
    if [ -d "$MYSQL_DATA" ]; then
        log_info "清空 $MYSQL_DATA ..."
        rm -rf "$MYSQL_DATA"/*
    fi

    # ---- 检查资源 ----
    for f in MySQL.tar.gz ODBC.tar.gz lib.tar.gz Config.tar.gz; do
        if [ ! -f "$DATA_DIR/$f" ]; then
            error_exit "缺少 $DATA_DIR/$f"
        fi
    done

    # ---- 安装 MySQL ----
    log_info "安装 MySQL..."
    cd "$DATA_DIR" || error_exit "无法进入 $DATA_DIR"
    [ ! -d "MySQL" ] && mkdir MySQL
    tar zxf MySQL.tar.gz -C MySQL/
    cd MySQL || error_exit "无法进入 MySQL 目录"
    for rpm in *.rpm; do
        [ -f "$rpm" ] && rpm -ivh "$rpm" --nodeps 2>/dev/null
    done
    cd "$DATA_DIR" || error_exit "无法返回 $DATA_DIR"

    # ---- 初始化数据库（MySQL 5.1.7 使用 mysql_install_db） ----
    if ! command -v mysql_install_db &>/dev/null; then
        error_exit "mysql_install_db 命令不存在，请检查 MySQL 安装包"
    fi
    mysql_install_db --user=mysql 2>/dev/null

    # ---- 启动 MySQL 并设置 root 密码 ----
    start_mysql
    mysql -e "SET old_passwords=0; grant all privileges on *.* to 'root'@'%' identified by '${MYSQL_PASS}' with grant option;" 2>/dev/null
    mysql -e "SET old_passwords=0; use mysql; update user set password=password('${MYSQL_PASS}') where user='root';" 2>/dev/null
    mysql -e "flush privileges;" 2>/dev/null
    log_info "MySQL 安装完成，root 密码: ${MYSQL_PASS}"

    # ---- 初始化游戏数据库 ----
    log_info "初始化游戏数据库..."
    local SQL_DIR_TMP="/tmp/tlbb_sql"
    mkdir -p "$SQL_DIR_TMP"
    [ -f "$DATA_DIR/tlbbdb.sql" ] && cp "$DATA_DIR/tlbbdb.sql" "$SQL_DIR_TMP/"
    [ -f "$DATA_DIR/web.sql" ] && cp "$DATA_DIR/web.sql" "$SQL_DIR_TMP/"
    if [ ! -f "$SQL_DIR_TMP/tlbbdb.sql" ] && [ -f "$DATA_DIR/MySQL.tar.gz" ]; then
        mkdir -p /tmp/mysql_extract
        tar zxf "$DATA_DIR/MySQL.tar.gz" -C /tmp/mysql_extract/ 2>/dev/null
        find /tmp/mysql_extract -name "tlbbdb.sql" -exec cp {} "$SQL_DIR_TMP/" \; 2>/dev/null
        find /tmp/mysql_extract -name "web.sql" -exec cp {} "$SQL_DIR_TMP/" \; 2>/dev/null
        rm -rf /tmp/mysql_extract
    fi

    mysql -uroot -p${MYSQL_PASS} -e "create database if not exists tlbbdb;" 2>/dev/null
    mysql -uroot -p${MYSQL_PASS} -e "create database if not exists web;" 2>/dev/null
    [ -f "$SQL_DIR_TMP/tlbbdb.sql" ] && mysql -uroot -p${MYSQL_PASS} tlbbdb < "$SQL_DIR_TMP/tlbbdb.sql" 2>/dev/null || log_info "警告: 未找到 tlbbdb.sql"
    [ -f "$SQL_DIR_TMP/web.sql" ] && mysql -uroot -p${MYSQL_PASS} web < "$SQL_DIR_TMP/web.sql" 2>/dev/null || log_info "警告: 未找到 web.sql"
    mysql -uroot -p${MYSQL_PASS} -e "flush privileges;" 2>/dev/null
    rm -rf "$SQL_DIR_TMP"
    log_info "数据库初始化完成"

    # ---- 创建 tlbb 用户 ----
    log_info "创建 tlbb 用户..."
    mysql -uroot -p${MYSQL_PASS} << SQLEOF
SET old_passwords=0;
GRANT ALL PRIVILEGES ON tlbbdb.* TO 'tlbb'@'localhost' IDENTIFIED BY '${MYSQL_TLBBDB_PASS}';
GRANT ALL PRIVILEGES ON web.* TO 'tlbb'@'localhost' IDENTIFIED BY '${MYSQL_TLBBDB_PASS}';
FLUSH PRIVILEGES;
SQLEOF
    mysql -utlbb -p${MYSQL_TLBBDB_PASS} -e "SELECT 1;" 2>/dev/null && log_info "tlbb 用户创建成功" || log_info "警告: tlbb 用户创建失败"

    # ---- 原有 32 位库（原 huanjing.sh） ----
    log_info "安装原有 32 位库..."
    yum -y install glibc.i686 2>/dev/null
    if [ -f "$DATA_DIR/lib.tar.gz" ]; then
        cd "$DATA_DIR" || error_exit "无法进入 $DATA_DIR"
        [ ! -d "lib" ] && mkdir lib
        tar zxf lib.tar.gz -C lib/
        cd lib || error_exit "无法进入 lib 目录"
        for rpm in *.rpm; do
            [ -f "$rpm" ] && rpm -ivh "$rpm" --nodeps --force 2>/dev/null
        done
        cd "$DATA_DIR" || error_exit "无法返回 $DATA_DIR"
    fi

    # ---- 额外 32 位库（整合自 setup.sh） ----
    log_info "安装额外 32 位库..."
    local missing=0
    for lib in ld-linux.so.2 libstdc++.so.6 libgcc_s.so.1 libz.so.1 libfreebl3.so; do
        if ! find /usr/lib /lib -name "$lib" 2>/dev/null | grep -q .; then
            log_info "  [缺失] $lib"
            missing=1
        fi
    done
    if [ $missing -eq 1 ]; then
        if [ -f "$DATA_DIR/lib32.tar.gz" ]; then
            log_info "从 lib32.tar.gz 安装..."
            mkdir -p /tmp/lib32_install
            tar zxf "$DATA_DIR/lib32.tar.gz" -C /tmp/lib32_install/
            cd /tmp/lib32_install || error_exit "无法进入 /tmp/lib32_install"
            local count=0
            for rpm in *.rpm; do
                [ -f "$rpm" ] || continue
                log_info "  安装 ($((++count))): $rpm"
                rpm -ivh "$rpm" --nodeps --force 2>/dev/null || true
            done
            cd / || error_exit "无法返回 /"
            rm -rf /tmp/lib32_install
            log_info "lib32 安装完成 (共 $count 个)"
        else
            log_info "yum 补充安装..."
            yum install -y glibc.i686 libgcc.i686 libstdc++.i686 zlib.i686 nss-softokn-freebl.i686 2>/dev/null || true
        fi
    else
        log_info "所有 32 位库已就绪"
    fi

    # ---- ODBC ----
    if [ -f "$DATA_DIR/ODBC.tar.gz" ]; then
        cd "$DATA_DIR" || error_exit "无法进入 $DATA_DIR"
        [ ! -d "ODBC" ] && mkdir ODBC
        tar zxf ODBC.tar.gz -C ODBC/
        # ODBC 驱动依赖的 32 位 libz（由 zlib.i686 包提供，不要手动做软链接）
        yum install -y zlib.i686 2>/dev/null || true
        cd ODBC || error_exit "无法进入 ODBC 目录"
        for rpm in *.rpm; do
            [ -f "$rpm" ] && rpm -ivh "$rpm" --nodeps 2>/dev/null
        done
        cd "$DATA_DIR" || error_exit "无法返回 $DATA_DIR"
    fi

    # ---- Config ----
    if [ -f "$DATA_DIR/Config.tar.gz" ]; then
        tar zxf "$DATA_DIR/Config.tar.gz" -C /etc 2>/dev/null
        chmod 644 /etc/my.cnf 2>/dev/null
        if [ -f /etc/odbc.ini ]; then
            sed -i "s/^\(Password[[:space:]]*=[[:space:]]*\).*/\1${MYSQL_PASS}/" /etc/odbc.ini
        fi
    fi
    if [ -f "$DATA_DIR/odbc.tar.gz" ]; then
        cd "$DATA_DIR" || error_exit "无法进入 $DATA_DIR"
        [ ! -d "odbc" ] && mkdir odbc
        tar zxf odbc.tar.gz -C odbc/
        cp odbc/* /usr/lib/ 2>/dev/null
    fi

    log_info "环境初始化完成！"
}

# ===================== 初始化 billing =====================
do_init_billing() {
    log_info "初始化 /home/billing（仅复制 billing 和 config.yaml）..."

    # 1. 检查源文件是否存在
    if [ ! -f "$BILLING_SOURCE/billing" ]; then
        error_exit "源文件 $BILLING_SOURCE/billing 不存在"
    fi
    if [ ! -f "$BILLING_SOURCE/config.yaml" ]; then
        error_exit "源文件 $BILLING_SOURCE/config.yaml 不存在"
    fi

    # 2. 若 billing 正在运行，先停止（避免覆盖正在使用的文件）
    if pgrep -f "./billing" >/dev/null 2>&1; then
        log_info "检测到 billing 正在运行，先停止..."
        cd /home/billing 2>/dev/null && ./billing stop 2>/dev/null
        sleep 2
        pkill -f "./billing" 2>/dev/null || true
    fi

    # 3. 确保目标目录存在
    mkdir -p "/home/billing"

    # 4. 复制两个文件（强制覆盖）
    cp -f "$BILLING_SOURCE/billing" "/home/billing/"
    cp -f "$BILLING_SOURCE/config.yaml" "/home/billing/"
    sed -i "s/^db_password:.*/db_password: '${MYSQL_TLBBDB_PASS}'/" "/home/billing/config.yaml"

    # 5. 设置权限
    chmod 755 "/home/billing"
    chmod +x "/home/billing/billing"

    log_info "billing 初始化完成（已覆盖 billing 和 config.yaml）"
}

# ===================== 初始化 tlbb =====================
do_init_tlbb() {
    log_info "初始化 /home/tlbb ..."
    local has_tar=false
    local has_dir=false
    [ -f "$TAR_FILE" ] && has_tar=true
    [ -d "$TLBB_DIR" ] && has_dir=true

    log_info "检测结果：压缩包 ($TAR_FILE) [$( $has_tar && echo "存在" || echo "不存在" )]，目录 ($TLBB_DIR) [$( $has_dir && echo "存在" || echo "不存在" )]"

    # 情况1: 有 tar 无目录 -> 解压
    if $has_tar && ! $has_dir; then
        log_info "解压 tlbb.tar.gz ..."
        tar zxf "$TAR_FILE" -C /home || error_exit "解压失败"
        mv "$TAR_FILE" "/home/tlbb_ok.tar.gz"
        log_info "解压成功"
        run_config_ip
        return
    fi

    # 情况2: 有 tar 有目录 -> 备份、删除、解压
    if $has_tar && $has_dir; then
        log_info "备份旧 tlbb 目录..."
        mkdir -p "$BACKUP_DIR"
        local seq=1
        while [ -f "$BACKUP_DIR/tlbb_$(date +%Y%m%d)_$(printf "%02d" $seq).tar.gz" ]; do
            ((seq++))
        done
        local bak_name="tlbb_$(date +%Y%m%d)_$(printf "%02d" $seq).tar.gz"
        tar czf "$BACKUP_DIR/$bak_name" -C /home tlbb || error_exit "备份失败"
        log_info "备份到 $BACKUP_DIR/$bak_name"
        rm -rf "$TLBB_DIR"
        tar zxf "$TAR_FILE" -C /home || error_exit "解压失败"
        mv "$TAR_FILE" "/home/tlbb_ok.tar.gz"
        log_info "换端/解压完成"
        run_config_ip
        return
    fi

    # 情况3: 无 tar 有目录 -> 仅执行配置
    if ! $has_tar && $has_dir; then
        log_info "tlbb 目录已存在，执行配置..."
        run_config_ip
        return
    fi

    # 情况4: 无 tar 无目录 -> 报错
    error_exit "缺少 /home/tlbb.tar.gz，请先上传服务端文件"
}

# ===================== 配置 IP =====================
run_config_ip() {
    local CONFIG_PY="$CONFIG_IP_DIR/config_ip.py"
    if [ -f "$CONFIG_PY" ]; then
        log_info "执行 $CONFIG_PY ..."
        python "$CONFIG_PY" && log_info "IP 配置完成" || log_info "警告: IP 配置失败"
    else
        log_info "跳过 IP 配置（$CONFIG_PY 不存在）"
    fi
}

# ===================== 启动服务端 =====================
do_start() {
    log_info "========== 启动服务端 =========="
    do_env_init          # 确保环境就绪（若已安装则启动 MySQL）
    do_init_billing
    do_init_tlbb

    if ! check_mysql; then
        error_exit "MySQL 未运行，无法启动 tlbb"
    fi
    if [ ! -d "$TLBB_DIR" ]; then
        error_exit "$TLBB_DIR 目录不存在"
    fi

    # ---- 启动 Billing ----
    if pgrep -f "./billing" >/dev/null 2>&1; then
        log_info "Billing 已在运行"
    else
        log_info "启动 Billing Server..."
        cd /home/billing || error_exit "无法进入 /home/billing"
        (./billing up >/dev/null 2>&1 &)
        sleep 3
        if pgrep -f "./billing" >/dev/null 2>&1; then
            log_info "Billing 启动完成"
        else
            log_info "警告: Billing 可能未正常启动，继续执行..."
        fi
    fi

    # ---- ShareMemory + World + Login + Server（临时脚本切壳） ----
    # 完整模拟原始 run.sh 的启动顺序，脚本启动完退出
    # 游戏进程成为孤儿 → 被 PID 1 收养 → 主 shell 不追踪 → 崩了也无通知
    log_info "通过临时脚本启动游戏进程..."
    mkdir -p /tmp/tlbb_start
    cat > /tmp/tlbb_start/launcher.sh << 'LAUNCHER'
#!/bin/bash
ulimit -n 65535

###### start ShareMemory ######
cd /home/tlbb/Server/
./shm clear >/dev/null 2>&1
rm -rf exit.cmd quitserver.cmd
./shm start >/dev/null 2>&1
echo " start ShareMemory ......"
sleep 30
echo " ShareMemory started completely !!!!!!"

###### start World ######
cd /home/tlbb/Server/
./World >/dev/null 2>&1 &
echo " start World ......"
sleep 5
echo " World started completely !!!!!!"

###### start Login ######
./Login >/dev/null 2>&1 &
echo " start Login ......"
sleep 1
echo " Login started completely !!!!!!"

###### start Server ######
cd /home/tlbb/Server/
./Server >/dev/null 2>&1 &
echo " start Server ......"
sleep 60
echo " Server started completely !!!!!!"
exit 0
LAUNCHER
    chmod +x /tmp/tlbb_start/launcher.sh
    /tmp/tlbb_start/launcher.sh >/dev/null 2>&1 &
    sleep 65

    # ---- 验证 ----
    for proc in "./World" "./Login" "./Server"; do
        if pgrep -f "$proc" >/dev/null 2>&1; then
            log_info "$(basename $proc) 运行中 ✅"
        else
            log_info "警告: $(basename $proc) 未运行（可能 segfault）"
        fi
    done

    echo ""
    echo "============================================================"
    echo "  游戏服务启动完成！"
    echo "============================================================"
}

# ===================== 关闭服务端 =====================
do_stop() {
    log_info "========== 关闭服务端 =========="
    log_info "通过临时脚本关闭游戏进程..."
    mkdir -p /tmp/tlbb_start
    cat > /tmp/tlbb_start/stopper.sh << 'STOPPER'
#!/bin/bash

###### stop Server ######
cd /home/tlbb/Server && touch quitserver.cmd
echo " stopping Server ......"

until
[ "$?" = "1" ]
do
  ps aux | grep -w "./Server " | grep -v grep >/dev/null 2>&1
done
echo " Server stoped completely !!!!!!"

###### stop Login ######
LOGINPID=`ps aux | grep -w "./Login" | grep -v grep | awk '{print $2}'`
kill -9 $LOGINPID
echo " Login is stopping ......"

until
[ "$?" = "1" ]
do
  ps aux | grep -w "./Login" | grep -v grep >/dev/null 2>&1
done
echo " Login stoped completely !!!!!!"

###### stop Billing ######
cd /home/billing
./billing stop
sleep 2
echo " Billing stoped completely !!!!!!"

###### stop World ######
WORLDPID=`ps aux | grep -w "./World" | grep -v grep | awk '{print $2}'`
kill -9 $WORLDPID
echo " World is stopping ......"

until
[ "$?" = "1" ]
do
  ps aux | grep -w "./World" | grep -v grep >/dev/null 2>&1
done
echo " World stoped completely !!!!!!"

###### stop ShareMemory ######
cd /home/tlbb/Server/ && touch exit.cmd
echo " ShareMemory is saving data ......"

until
[ "$?" = "1" ]
do
  ps aux | grep -w "./ShareMemory" | grep -v grep >/dev/null 2>&1
done
echo " ShareMemory stoped completely !!!!!!"
exit 0
STOPPER
    chmod +x /tmp/tlbb_start/stopper.sh
    /tmp/tlbb_start/stopper.sh >/dev/null 2>&1 &
    sleep 2
    # 等 stopper 完成
    while pgrep -f "/tmp/tlbb_start/stopper.sh" >/dev/null 2>&1; do
        sleep 1
    done
    log_info "所有游戏进程已关闭"
    stop_mysql
    echo ""
    echo "============================================================"
    echo "  现在可以关闭容器环境了"
    echo "============================================================"
}

# ===================== 备份数据库 =====================
do_backup() {
    log_info "========== 备份数据库 ==========="
    local was_running=false
    check_mysql && was_running=true

    if ! $was_running; then
        start_mysql
    fi

    if ! command -v mysqldump &>/dev/null; then
        error_exit "mysqldump 命令不存在"
    fi

    mkdir -p "$BACKUP_DIR"

    for db in "${DATABASES[@]}"; do
        local today
        today=$(date +%Y%m%d)
        local max=0
        for f in "$BACKUP_DIR"/${db}_${today}_*.sql; do
            [ -f "$f" ] || continue
            local base
            base=$(basename "$f" .sql)
            local num=${base##*_}
            [ "$num" -gt "$max" ] 2>/dev/null && max=$num
        done
        local seq
        seq=$(printf "%02d" $((max + 1)))
        local filepath="$BACKUP_DIR/${db}_${today}_${seq}.sql"
        log_info "导出 $db -> $filepath ..."
        mysqldump -u"$MYSQL_USER" -p"$MYSQL_PASS" "$db" > "$filepath" 2>/dev/null || error_exit "导出 $db 失败"
        log_info "导出 $db 成功"
    done

    if ! $was_running; then
        stop_mysql
    fi
    log_info "备份完成"
}

# ===================== 还原数据库 =====================
do_import() {
    log_info "========== 还原数据库 ==========="
    for f in tlbbdb.sql web.sql; do
        if [ ! -f "$SQL_DIR/$f" ]; then
            error_exit "$SQL_DIR/$f 不存在"
        fi
    done

    local was_running=false
    check_mysql && was_running=true

    if ! $was_running; then
        start_mysql
    fi

    log_info "导入 tlbbdb.sql ..."
    mysql -u"$MYSQL_USER" -p"$MYSQL_PASS" tlbbdb < "$SQL_DIR/tlbbdb.sql" || error_exit "导入 tlbbdb 失败"
    log_info "导入 tlbbdb 成功"

    log_info "导入 web.sql ..."
    mysql -u"$MYSQL_USER" -p"$MYSQL_PASS" web < "$SQL_DIR/web.sql" || error_exit "导入 web 失败"
    log_info "导入 web 成功"

    if ! $was_running; then
        stop_mysql
    fi
    log_info "还原完成"
}

# ===================== 新增：检测服务状态 =====================
do_check_status() {
    log_info "========== 检测服务状态 =========="
    # 检测三个核心游戏服务
    local services=("./World" "./Login" "./Server")
    for svc in "${services[@]}"; do
        if pgrep -f "$svc" >/dev/null 2>&1; then
            log_info "$(basename $svc) 运行中 ✅"
        else
            log_info "$(basename $svc) 未运行 ❌"
        fi
    done
    # 检测 Billing
    if pgrep -f "./billing" >/dev/null 2>&1; then
        log_info "billing 运行中 ✅"
    else
        log_info "billing 未运行 ❌"
    fi
    # 检测 MySQL
    if check_mysql; then
        log_info "MySQL 运行中 ✅"
    else
        log_info "MySQL 未运行 ❌"
    fi
    echo ""
}

# ===================== 菜单 =====================
show_menu() {
    clear
    echo "========================================"
    echo "        服务管理菜单"
    echo "========================================"
    echo "  1. 启动服务端"
    echo "  2. 关闭服务端"
    echo "  3. 备份数据库"
    echo "  4. 还原数据库"
    echo "  5. 一键换端"
    echo "  6. 检测服务状态"
    echo "  0. 退出"
    echo "========================================"
    echo -n "请输入选项 [0-6]: "
}

# ===================== 主循环 =====================
while true; do
    show_menu
    read choice
    case $choice in
        1) do_start ;;
        2) do_stop ;;
        3) do_backup ;;
        4) do_import ;;
        5) do_init_tlbb
           log_info "一键换端已完成，请使用选项 1 启动服务端" ;;
        6) do_check_status ;;
        0) echo "退出菜单。"
           exit 0 ;;
        *) echo "无效选项，请重新输入。" ;;
    esac
    echo ""
    echo -n "按任意键继续... "
    read -n 1
    echo ""
done