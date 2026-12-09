FROM centos:7

ENV TZ=Asia/Shanghai \
    SERVER_IP=127.0.0.1 \
    GAME_PORT=3731 \
    LOGIN_PORT=7384 \
    MYSQL_ROOT_PASS=rt123456 \
    MYSQL_TLBBDB_PASS=tlbb1234

RUN ln -sf /usr/share/zoneinfo/Asia/Shanghai /etc/localtime

WORKDIR /

COPY menu.sh /menu.sh
COPY init /init/
COPY build/install-runtime.sh /tmp/install-runtime.sh
COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh

# 构建时预装 MySQL 5.1.73 / ODBC / 32 位库；运行时不再 rpm 安装
RUN chmod +x /tmp/install-runtime.sh /usr/local/bin/docker-entrypoint.sh \
    && /tmp/install-runtime.sh \
    && rm -f /tmp/install-runtime.sh

RUN chmod +x /menu.sh /init/menu.sh /init/run.sh /init/stop.sh \
    /init/run/init_billing.sh /init/run/init_tlbb.sh \
    /init/run/init_huanjing/init_huanjing.sh \
    /init/run/billing/billing \
    /init/mysql/*.sh /init/stop/*.sh

# 3731 游戏服 / 7384 登录服 / 3306 MySQL / 12680 billing
EXPOSE 3731 7384 3306 12680

ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]

# 进入 shell 后执行 /menu.sh；也可以 docker run -it ... /init/menu.sh 直接进菜单。
CMD ["/bin/bash"]
