#!/bin/bash
# 构建时安装 MySQL 5.1.73 / ODBC / 32 位兼容库。
# 运行时不再执行 rpm 安装，只做数据目录初始化和 SQL 导入。
set -e

DATA_DIR="/init/run/init_huanjing/data"
TMP_DIR="/tmp/tlbb-runtime"

rm -rf "$TMP_DIR"
mkdir -p "$TMP_DIR"

# MySQL RPM 的 scriptlets 在 Docker build 里可能尝试启动服务，
# 这里用 --noscripts，并手动创建 mysql 用户/目录。
groupadd -r mysql 2>/dev/null || true
useradd -r -g mysql -s /sbin/nologin -d /var/lib/mysql mysql 2>/dev/null || true

install_rpms() {
    local name="$1"
    local dir="$TMP_DIR/$name"
    mkdir -p "$dir"
    tar zxf "$DATA_DIR/$name.tar.gz" -C "$dir"
    cd "$dir" || exit 1
    for rpm in *.rpm; do
        [ -f "$rpm" ] || continue
        rpm -ivh --nodeps --noscripts --force "$rpm" || true
    done
    cd / || exit 1
}

install_rpms MySQL
install_rpms ODBC
install_rpms lib
install_rpms lib32
ldconfig 2>/dev/null || true

# my.cnf / odbc.ini / odbcinst.ini
tar zxf "$DATA_DIR/Config.tar.gz" -C /etc
chmod 644 /etc/my.cnf /etc/odbc.ini /etc/odbcinst.ini 2>/dev/null || true

# SQL 文件单独放到 /opt，entrypoint 首次初始化时导入
mkdir -p /opt/tlbb-sql
tar zxf "$DATA_DIR/MySQL.tar.gz" -C /opt/tlbb-sql tlbbdb.sql web.sql

# 数据目录保持为空，首次容器启动时由 entrypoint 初始化
mkdir -p /var/lib/mysql /var/run/mysqld
chown -R mysql:mysql /var/lib/mysql /var/run/mysqld
rm -rf /var/lib/mysql/*

rm -rf "$TMP_DIR"

command -v mysqld >/dev/null || { echo "ERROR: mysqld not installed"; exit 1; }
command -v mysql >/dev/null || { echo "ERROR: mysql client not installed"; exit 1; }
command -v mysqladmin >/dev/null || { echo "ERROR: mysqladmin not installed"; exit 1; }

if [ ! -f /usr/lib/libmyodbc3.so ] && [ ! -f /usr/lib64/libmyodbc3.so ]; then
    echo "WARNING: libmyodbc3.so not found"
fi

echo "runtime installed: $(mysqld --version 2>/dev/null || true)"
