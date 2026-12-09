#!/bin/bash
# 运行时只做 MySQL 数据目录初始化 + SQL 导入，不再安装 RPM。
set -e

MYSQL_DATA="/var/lib/mysql"
ROOT_PASS="${MYSQL_ROOT_PASS:-rt123456}"
TLBB_PASS="${MYSQL_TLBBDB_PASS:-tlbb1234}"

mkdir -p "$MYSQL_DATA" /var/run/mysqld
chown -R mysql:mysql "$MYSQL_DATA" /var/run/mysqld 2>/dev/null || true

if [ ! -d "$MYSQL_DATA/mysql" ]; then
    echo "[entrypoint] 首次启动：初始化 MySQL 数据目录并导入 tlbbdb/web ..."

    mysql_install_db --user=mysql >/tmp/mysql_install.log 2>&1 || {
        echo "[entrypoint] mysql_install_db 失败："
        cat /tmp/mysql_install.log
        exit 1
    }

    nohup /usr/sbin/mysqld --user=mysql >/tmp/mysql-init.log 2>&1 &
    for i in $(seq 1 30); do
        if mysqladmin ping >/dev/null 2>&1; then break; fi
        sleep 1
    done

    # 设置 root 密码（首次初始化时 root 无密码）
    mysql -e "SET old_passwords=0; grant all privileges on *.* to 'root'@'%' identified by '${ROOT_PASS}' with grant option;" 2>/dev/null || true
    mysql -e "SET old_passwords=0; use mysql; update user set password=password('${ROOT_PASS}') where user='root';" 2>/dev/null || true
    mysql -e "flush privileges;" 2>/dev/null || true

    mysql -uroot -p"${ROOT_PASS}" -e "create database if not exists tlbbdb; create database if not exists web;" 2>/dev/null || true
    mysql -uroot -p"${ROOT_PASS}" tlbbdb < /opt/tlbb-sql/tlbbdb.sql 2>/dev/null || true
    mysql -uroot -p"${ROOT_PASS}" web < /opt/tlbb-sql/web.sql 2>/dev/null || true

    mysql -uroot -p"${ROOT_PASS}" <<SQLEOF 2>/dev/null || true
SET old_passwords=0;
GRANT ALL PRIVILEGES ON tlbbdb.* TO 'tlbb'@'localhost' IDENTIFIED BY '${TLBB_PASS}';
GRANT ALL PRIVILEGES ON web.* TO 'tlbb'@'localhost' IDENTIFIED BY '${TLBB_PASS}';
FLUSH PRIVILEGES;
SQLEOF

    sed -i "s/^\(Password[[:space:]]*=[[:space:]]*\).*/\1${ROOT_PASS}/" /etc/odbc.ini 2>/dev/null || true
    echo "[entrypoint] MySQL 初始化完成"
fi

# 确保 MySQL 在运行（菜单/脚本会直接使用）
if ! pgrep -f "/usr/sbin/mysqld" >/dev/null 2>&1; then
    nohup /usr/sbin/mysqld --user=mysql >/tmp/mysql.log 2>&1 &
    for i in $(seq 1 20); do
        if mysqladmin -uroot -p"${ROOT_PASS}" ping >/dev/null 2>&1; then break; fi
        sleep 1
    done
fi

exec "$@"
