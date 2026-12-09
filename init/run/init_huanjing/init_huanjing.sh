run_huanjing_install() {

LOCAL_DIR="$(cd "$(dirname "$0")" && pwd)"
DATA_DIR="$LOCAL_DIR/data"
MYSQL_ROOT_PASS="${MYSQL_ROOT_PASS:-rt123456}"
MYSQL_TLBBDB_PASS="${MYSQL_TLBBDB_PASS:-tlbb1234}"

# 镜像构建时已经装好 MySQL，且 entrypoint 已初始化数据目录：
# 这里只确保 mysqld 在运行，不再重复 rpm 安装和导入 SQL。
if [ -x /usr/sbin/mysqld ] && [ -d /var/lib/mysql/mysql ]; then
    echo "MySQL 已预装并初始化，跳过环境安装"
    if ! pgrep -f "/usr/sbin/mysqld" >/dev/null 2>&1; then
        nohup /usr/sbin/mysqld --user=mysql >/tmp/mysql.log 2>&1 &
        for i in $(seq 1 20); do
            if mysqladmin -uroot -p"${MYSQL_ROOT_PASS}" ping >/dev/null 2>&1; then break; fi
            sleep 1
        done
    fi
    return 0
fi

# ========== 创建统一的临时工作目录 ==========
TEMP_DIR="/tmp/tlbb_install_$$"
mkdir -p "$TEMP_DIR"
echo "临时工作目录: $TEMP_DIR"

# 检查系统
echo "系统: $(cat /etc/redhat-release 2>/dev/null || echo 'Unknown')"

# 检查必备资源文件
missing=0
for f in MySQL.tar.gz ODBC.tar.gz lib.tar.gz Config.tar.gz; do
    if [ ! -f "$DATA_DIR/$f" ]; then
        echo "错误: 缺少 $DATA_DIR/$f"
        missing=1
    fi
done
if [ "$missing" -eq 1 ]; then
    echo "请将所需文件放入 $DATA_DIR 目录"
    exit 1
fi

# ---------- 安装 MySQL ----------
echo "正在安装 MySQL..."
mkdir -p "$TEMP_DIR/MySQL"
tar zxf "$DATA_DIR/MySQL.tar.gz" -C "$TEMP_DIR/MySQL/"
cd "$TEMP_DIR/MySQL"
for rpm in *.rpm; do
    [ -f "$rpm" ] && rpm -ivh "$rpm" --nodeps 2>/dev/null
done
cd "$DATA_DIR"

# 初始化并启动
if [ ! -f /var/lib/mysql/mysql/user.frm ]; then
    mysql_install_db --user=mysql 2>/dev/null
fi
if ! pgrep -f "/usr/sbin/mysqld" >/dev/null 2>&1; then
    nohup /usr/sbin/mysqld --user=mysql > /tmp/mysql.log 2>&1 &
fi
for i in $(seq 1 30); do
    if mysqladmin ping >/dev/null 2>&1; then
        break
    fi
    sleep 1
done

# 设置 root 密码
mysql -e "SET old_passwords=0; grant all privileges on *.* to 'root'@'%' identified by '${MYSQL_ROOT_PASS}' with grant option;" 2>/dev/null
mysql -e "SET old_passwords=0; use mysql; update user set password=password('${MYSQL_ROOT_PASS}') where user='root';" 2>/dev/null
mysql -e "flush privileges;" 2>/dev/null
echo "MySQL 安装完成，root 密码: ${MYSQL_ROOT_PASS}"

# ---------- 初始化数据库 ----------
echo "初始化游戏数据库..."
SQL_DIR="/tmp/tlbb_sql"
mkdir -p "$SQL_DIR"
if [ -f "$DATA_DIR/tlbbdb.sql" ]; then
    cp "$DATA_DIR/tlbbdb.sql" "$SQL_DIR/"
fi
if [ -f "$DATA_DIR/web.sql" ]; then
    cp "$DATA_DIR/web.sql" "$SQL_DIR/"
fi
# 如果缺少 sql 文件，从 MySQL.tar.gz 中提取
if [ ! -f "$SQL_DIR/tlbbdb.sql" ] || [ ! -f "$SQL_DIR/web.sql" ]; then
    mkdir -p "$TEMP_DIR/mysql_extract"
    tar zxf "$DATA_DIR/MySQL.tar.gz" -C "$TEMP_DIR/mysql_extract/" 2>/dev/null
    find "$TEMP_DIR/mysql_extract" -name "tlbbdb.sql" -exec cp {} "$SQL_DIR/" \; 2>/dev/null
    find "$TEMP_DIR/mysql_extract" -name "web.sql" -exec cp {} "$SQL_DIR/" \; 2>/dev/null
fi

mysql -uroot -p${MYSQL_ROOT_PASS} -e "create database if not exists tlbbdb;" 2>/dev/null
mysql -uroot -p${MYSQL_ROOT_PASS} -e "create database if not exists web;" 2>/dev/null

# 导入 tlbbdb 并验证
if [ -f "$SQL_DIR/tlbbdb.sql" ]; then
    echo "  正在导入 tlbbdb.sql ..."
    mysql -uroot -p${MYSQL_ROOT_PASS} tlbbdb < "$SQL_DIR/tlbbdb.sql"
    if [ $? -eq 0 ]; then
        table_count=$(mysql -uroot -p${MYSQL_ROOT_PASS} tlbbdb -e "SHOW TABLES;" 2>/dev/null | tail -n +2 | wc -l)
        if [ "$table_count" -gt 0 ]; then
            echo "  ✅ tlbbdb 导入成功，共 $table_count 个表"
        else
            echo "  ❌ tlbbdb 导入后未检测到任何表，可能 SQL 文件为空或导入失败"
            exit 1
        fi
    else
        echo "  ❌ tlbbdb 导入失败（mysql 命令返回非零）"
        exit 1
    fi
else
    echo "  ⚠️  未找到 tlbbdb.sql，跳过导入"
fi

# 导入 web 并验证
if [ -f "$SQL_DIR/web.sql" ]; then
    echo "  正在导入 web.sql ..."
    mysql -uroot -p${MYSQL_ROOT_PASS} web < "$SQL_DIR/web.sql"
    if [ $? -eq 0 ]; then
        table_count=$(mysql -uroot -p${MYSQL_ROOT_PASS} web -e "SHOW TABLES;" 2>/dev/null | tail -n +2 | wc -l)
        if [ "$table_count" -gt 0 ]; then
            echo "  ✅ web 导入成功，共 $table_count 个表"
        else
            echo "  ❌ web 导入后未检测到任何表，可能 SQL 文件为空或导入失败"
            exit 1
        fi
    else
        echo "  ❌ web 导入失败（mysql 命令返回非零）"
        exit 1
    fi
else
    echo "  ⚠️  未找到 web.sql，跳过导入"
fi

mysql -uroot -p${MYSQL_ROOT_PASS} -e "flush privileges;" 2>/dev/null
rm -rf "$SQL_DIR"
echo "数据库初始化完成"

# ---------- 创建 tlbb 用户 ----------
echo "创建 tlbb 普通用户..."
mysql -uroot -p${MYSQL_ROOT_PASS} << SQLEOF
SET old_passwords=0;
GRANT ALL PRIVILEGES ON tlbbdb.* TO 'tlbb'@'localhost' IDENTIFIED BY '${MYSQL_TLBBDB_PASS}';
GRANT ALL PRIVILEGES ON web.* TO 'tlbb'@'localhost' IDENTIFIED BY '${MYSQL_TLBBDB_PASS}';
FLUSH PRIVILEGES;
SQLEOF
mysql -utlbb -p${MYSQL_TLBBDB_PASS} -e "SELECT 1;" 2>/dev/null && echo "用户 tlbb@localhost 创建成功" || echo "警告: tlbb 用户创建失败，请手动检查"

# ---------- 原有 32 位库（原 huanjing.sh） ----------
echo "安装依赖组件..."
yum -y install glibc.i686 2>/dev/null

if [ -f "$DATA_DIR/lib.tar.gz" ]; then
    mkdir -p "$TEMP_DIR/lib"
    tar zxf "$DATA_DIR/lib.tar.gz" -C "$TEMP_DIR/lib/"
    cd "$TEMP_DIR/lib"
    for rpm in *.rpm; do
        [ -f "$rpm" ] && rpm -ivh "$rpm" --nodeps --force 2>/dev/null
    done
    cd "$DATA_DIR"
fi

# ---------- 额外 32 位库（整合自 data/setup.sh） ----------
echo "安装额外 32 位兼容库..."

# 【新增】明确检查 lib32.tar.gz 是否存在（仅信息输出）
if [ -f "$DATA_DIR/lib32.tar.gz" ]; then
    echo "  [信息] 发现 lib32.tar.gz，将优先使用本地包安装"
else
    echo "  [信息] 未找到 lib32.tar.gz，将尝试 yum 安装"
fi

check_32bit_libs() {
    local missing=0
    for lib in ld-linux.so.2 libstdc++.so.6 libgcc_s.so.1 libz.so.1 libfreebl3.so; do
        if ! find /usr/lib /lib -name "$lib" 2>/dev/null | grep -q .; then
            echo "  [缺失] $lib"
            missing=1
        else
            echo "  [OK] $lib"
        fi
    done
    return $missing
}

install_32bit_libs() {
    if [ -f "$DATA_DIR/lib32.tar.gz" ]; then
        echo "  发现 lib32.tar.gz，从本地包安装..."
        mkdir -p "$TEMP_DIR/lib32"
        tar zxf "$DATA_DIR/lib32.tar.gz" -C "$TEMP_DIR/lib32/"
        cd "$TEMP_DIR/lib32"
        local count=0
        for rpm in *.rpm; do
            [ -f "$rpm" ] || continue
            echo "  安装 ($((++count))/5): $rpm"
            rpm -ivh "$rpm" --nodeps --force 2>/dev/null || true
        done
        cd /
        # 不在此处删除，留待最后统一清理
    else
        echo "  未找到 lib32.tar.gz，尝试 yum 补充安装..."
        yum install -y glibc.i686 libgcc.i686 libstdc++.i686 zlib.i686 nss-softokn-freebl.i686 2>/dev/null || true
        echo "  yum 补充安装完成"
    fi
}

if check_32bit_libs; then
    echo "  [OK] setup.sh 目标库已就绪"
else
    install_32bit_libs
fi

# ---------- ODBC ----------
# 检查 ODBC 是否已安装
ODBC_INSTALLED=0
if command -v isql >/dev/null 2>&1; then
    echo "  [信息] 检测到 isql 命令，ODBC 已安装"
    ODBC_INSTALLED=1
elif [ -f /usr/lib/libodbc.so ] || [ -f /usr/lib64/libodbc.so ]; then
    echo "  [信息] 检测到 libodbc.so，ODBC 已安装"
    ODBC_INSTALLED=1
fi

if [ "$ODBC_INSTALLED" -eq 1 ]; then
    echo "  [跳过] ODBC 已存在，不重复安装 RPM 包"
else
    if [ -f "$DATA_DIR/ODBC.tar.gz" ]; then
        mkdir -p "$TEMP_DIR/ODBC"
        tar zxf "$DATA_DIR/ODBC.tar.gz" -C "$TEMP_DIR/ODBC/"
        ln -sf /usr/lib64/libz.so.1 /usr/lib/lib 2>/dev/null
        cd "$TEMP_DIR/ODBC"
        for rpm in *.rpm; do
            [ -f "$rpm" ] && rpm -ivh "$rpm" --nodeps 2>/dev/null
        done
        cd "$DATA_DIR"
    fi
fi

# ---------- Config ----------
if [ -f "$DATA_DIR/Config.tar.gz" ]; then
    tar zxf "$DATA_DIR/Config.tar.gz" -C /etc 2>/dev/null
    chmod 644 /etc/my.cnf 2>/dev/null
    if [ -f /etc/odbc.ini ]; then
        sed -i "s/^\(Password[[:space:]]*=[[:space:]]*\).*/\1${MYSQL_ROOT_PASS}/" /etc/odbc.ini
    fi
fi

# 小写 odbc（如果存在，复制库文件）
if [ -f "$DATA_DIR/odbc.tar.gz" ]; then
    mkdir -p "$TEMP_DIR/odbc"
    tar zxf "$DATA_DIR/odbc.tar.gz" -C "$TEMP_DIR/odbc/"
    cp "$TEMP_DIR/odbc/"* /usr/lib/ 2>/dev/null
fi
echo "依赖安装完成"

# ---------- 清理所有临时文件（统一删除 TEMP_DIR） ----------
echo "清理临时目录 $TEMP_DIR ..."
rm -rf "$TEMP_DIR"
echo "临时目录已清理"

# ---------- 输出 ----------
echo "============================================================"
echo "  安装完成！"
echo "  MySQL 用户: root 密码: ${MYSQL_ROOT_PASS}"
echo "  MySQL 用户: tlbb 密码: ${MYSQL_TLBBDB_PASS}"
echo "  数据库: tlbbdb、web"
echo "============================================================"

}  # end of run_huanjing_install

run_huanjing_install
