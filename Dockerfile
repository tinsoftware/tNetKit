# tNetKit – máy nhận chạy nền (NAS Synology / QNAP / TrueNAS / Unraid, máy chủ Linux, Docker)
#   docker build -t tnetkit .
#   docker compose up -d        (xem docker-compose.yml)
# Mặc định: máy nhận kiểm kê máy trạm (TCP 8770) + bộ nhận nhật ký thiết bị (syslog 1514 UDP/TCP, SNMP trap 1162 UDP)
# + giám sát kết nối + cảnh báo. Dữ liệu (cài đặt, mã đăng ký, máy trạm, nhật ký) ở /data – gắn volume để giữ lại.
# Không cần NET_ADMIN / NET_RAW, không cần privileged. Chạy bằng root trong container như tFolderAudit (thư mục ./data do
# Docker tạo trên NAS thuộc root – người dùng khác không ghi được).

ARG BASE=debian:bookworm-slim
FROM ${BASE} AS build
RUN apt-get update && apt-get install -y --no-install-recommends fpc && rm -rf /var/lib/apt/lists/*
WORKDIR /src
COPY src ./src
COPY assets/tnk_data.res ./assets/tnk_data.res
COPY tnkcli.lpr ./
RUN mkdir -p lib/cli bin && fpc -O2 -Xs -dTNK_CONSOLE -Fusrc -FUlib/cli -FEbin tnkcli.lpr

FROM ${BASE}
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates tzdata curl iproute2 \
 && rm -rf /var/lib/apt/lists/* && mkdir -p /data
COPY --from=build /src/bin/tnkcli /usr/local/bin/tnetkit
# cùng kiểu tên lệnh với tfolderaudit-cli / tcleankit-cli (hệ sinh thái tKit)
RUN ln -s /usr/local/bin/tnetkit /usr/local/bin/tnetkit-cli
ENV TNK_DATA=/data TZ=Asia/Ho_Chi_Minh
VOLUME ["/data"]
EXPOSE 8770/tcp 1514/udp 1514/tcp 1162/udp
HEALTHCHECK --interval=60s --timeout=5s CMD ["curl", "-fsS", "-o", "/dev/null", "http://127.0.0.1:8770/api/inv/ping"]
ENTRYPOINT ["/usr/local/bin/tnetkit"]
CMD ["--agent", "--with-collector", "--with-logs"]
