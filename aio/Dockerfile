# Rakazo AIO（实验版）：单外层容器，内嵌 dockerd 跑官方 standalone 多容器栈。
# ⚠️ 必须 --privileged 运行，权限等同宿主 root。只适合尝鲜/演示，
#    长期用请走 ../compose 一键包或 ../vm 虚拟机版。原理与取舍见根 README。
FROM docker:27-dind

# 钉版：升级 Rakazo = 改这里 + 重 build（内层镜像按 tag 拉新）
ENV RAKAZO_IMAGE_TAG=v0.36.0 \
    RAKAZO_COMPUTER_IMAGE_TAG=v0.36.0 \
    RAKAZO_WEB_BIND=0.0.0.0 \
    RAKAZO_WEB_PORT=5173

WORKDIR /opt/rakazo
COPY docker-compose.yml /opt/rakazo/docker-compose.yml
COPY entrypoint.sh /usr/local/bin/rakazo-aio-entrypoint
RUN chmod +x /usr/local/bin/rakazo-aio-entrypoint

# 数据全在内层 docker 的卷里 => 持久化 /var/lib/docker 一个卷即可
VOLUME ["/var/lib/docker"]
EXPOSE 5173
HEALTHCHECK --interval=15s --timeout=5s --start-period=180s --retries=20 \
  CMD wget -qO- http://127.0.0.1:5173/ >/dev/null 2>&1 || exit 1
ENTRYPOINT ["/usr/local/bin/rakazo-aio-entrypoint"]
