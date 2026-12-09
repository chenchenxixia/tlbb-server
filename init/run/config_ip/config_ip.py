#!/usr/bin/env python2
# -*- coding: utf-8 -*-
from __future__ import print_function
import re
import os
import shutil

# ========== 路径定义 ==========
# 脚本所在目录
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))

# 配置文件（均位于脚本目录下）
LOGIN_INFO   = os.path.join(SCRIPT_DIR, "LoginInfo.ini")
SERVER_INFO  = os.path.join(SCRIPT_DIR, "ServerInfo.ini")
SHAREMEM_INFO = os.path.join(SCRIPT_DIR, "ShareMemInfo.ini")

# 目标目录
TARGET_DIR = "/home/tlbb/Server/Config"

# 可被环境变量覆盖的IP/端口
SERVER_IP   = os.environ.get("SERVER_IP", "127.0.0.1")
GAME_PORT   = os.environ.get("GAME_PORT", "3731")
LOGIN_PORT  = os.environ.get("LOGIN_PORT", "7384")
DB_PASS     = os.environ.get("MYSQL_TLBBDB_PASS", "tlbb1234")

# ========== 编辑函数（不变） ==========
def edit_file(path, replacements_sectioned):
    with open(path, 'rb') as f:
        raw = f.read()

    if b'\r\n' in raw:
        lines = raw.split(b'\r\n')
        has_cr = True
    else:
        lines = raw.split(b'\n')
        has_cr = False

    section = ""
    new_lines = []
    for line in lines:
        decoded = line.decode('utf-8', errors='replace')

        m = re.match(r'^\[(.+)\]', decoded)
        if m:
            section = m.group(1)

        for sec_name, rules in replacements_sectioned:
            if sec_name is not None and sec_name != section:
                continue
            for key, new_val in rules:
                decoded = re.sub(
                    r'^(' + re.escape(key) + r'=)[^\t;]*',
                    r'\g<1>' + new_val,
                    decoded
                )

        new_lines.append(decoded.encode('utf-8'))

    eol = b'\r\n' if has_cr else b'\n'
    with open(path, 'wb') as f:
        f.write(eol.join(new_lines))

# ========== 执行修改 ==========
print("==> 1. LoginInfo.ini")
edit_file(LOGIN_INFO, [
    (None, [
        ("DBIP", "localhost"),
        ("DBPort", "3306"),
        ("DBName", "tlbbdb"),
        ("DBUser", "tlbb"),
        ("DBPassword", DB_PASS),
    ]),
])
print("    done")

print("==> 2. ServerInfo.ini")
edit_file(SERVER_INFO, [
    ("Billing", [
        ("Number", "1"),
        ("IP0", "127.0.0.1"),
        ("Port0", "12680"),
    ]),
    ("Server0", [
        ("IP0", SERVER_IP),
        ("Port0", GAME_PORT),
    ]),
    ("Server1", [
        ("IP0", SERVER_IP),
        ("Port0", LOGIN_PORT),
    ]),
])
print("    done")

print("==> 3. ShareMemInfo.ini")
edit_file(SHAREMEM_INFO, [
    ("System", [
        ("DBIP", "localhost"),
        ("DBPort", "3306"),
        ("DBName", "tlbbdb"),
        ("DBUser", "tlbb"),
        ("DBPassword", DB_PASS),
    ]),
])
print("    done")

# ========== 复制到目标目录并设置权限 ==========
if not os.path.exists(TARGET_DIR):
    os.makedirs(TARGET_DIR)

for src in [LOGIN_INFO, SERVER_INFO, SHAREMEM_INFO]:
    if not os.path.exists(src):
        print("Warning: {} not found, skip".format(src))
        continue
    dst = os.path.join(TARGET_DIR, os.path.basename(src))
    shutil.copy2(src, dst)
    os.chmod(dst, 0o777)
    print("Copied {} -> {} (mode 777)".format(src, dst))

print("")
print("完成！ SERVER_IP={}  GAME_PORT={}  LOGIN_PORT={}".format(
    SERVER_IP, GAME_PORT, LOGIN_PORT))