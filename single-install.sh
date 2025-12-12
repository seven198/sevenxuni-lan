#!/bin/bash
set -e

CONFIG_DIR="/opt/wg-easy"
ENV_FILE="$CONFIG_DIR/wg-easy.env"

# ------------------------------
# 颜色
# ------------------------------
green(){ echo -e "\033[32m$1\033[0m"; }
red(){ echo -e "\033[31m$1\033[0m"; }
yellow(){ echo -e "\033[33m$1\033[0m"; }

# ------------------------------
# 自动识别公网 IP
# ------------------------------
detect_public_ip() {
    SOURCES=(
        "https://api.ipify.org"
        "https://ifconfig.me"
        "https://ipinfo.io/ip"
        "https://ident.me"
    )

    for url in "${SOURCES[@]}"; do
        IP=$(curl -s --max-time 3 "$url")
        if [[ $IP =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
            echo "$IP"
            return
        fi
    done

    read -p "自动检测失败，请手动输入公网 IP：" IP
    echo "$IP"
}

# ------------------------------
# 安装 WG-Easy + WireGuard
# ------------------------------
install_all() {
    SERVER_IP=$(detect_public_ip)
    green "检测到公网 IP：$SERVER_IP"

    mkdir -p $CONFIG_DIR

    # 创建配置文件
    cat > $ENV_FILE <<EOF
WG_HOST=$SERVER_IP
PASSWORD=admin123
WG_PORT=51820
WG_DEFAULT_ADDRESS=10.8.0.x
WG_DEFAULT_DNS=1.1.1.1
EOF

    yellow "[1/3] 安装 Docker ..."
    if ! command -v docker >/dev/null 2>&1; then
        curl -fsSL https://get.docker.com | bash
    fi
    systemctl enable docker
    systemctl start docker

    yellow "[2/3] 删除旧容器（如有）..."
    docker rm -f wg-easy 2>/dev/null || true

    yellow "[3/3] 启动 WG-Easy ..."
    docker run -d \
      --name=wg-easy \
      --env-file=$ENV_FILE \
      -p 51820:51820/udp \
      -p 51821:51821/tcp \
      --cap-add=NET_ADMIN \
      --cap-add=SYS_MODULE \
      --sysctl="net.ipv4.conf.all.src_valid_mark=1" \
      --restart unless-stopped \
      weejewel/wg-easy

    green "============================================"
    green "  WireGuard + WG-Easy 部署成功！"
    green "============================================"
    green "后台地址：http://$SERVER_IP:51821"
    green "默认密码：admin123"
    green "UDP 端口：51820"
    green "============================================"
}

# ------------------------------
# 添加客户端
# ------------------------------
add_client() {
    read -p "请输入客户端名称（如：mypc）： " NAME
    docker exec wg-easy /usr/bin/wg-easy add "$NAME"

    green "客户端 $NAME 创建成功！请前往后台下载配置或扫码加入。"
}

# ------------------------------
# 删除客户端
# ------------------------------
delete_client() {
    read -p "请输入要删除的客户端名称： " NAME
    docker exec wg-easy /usr/bin/wg-easy remove "$NAME"
    red "客户端 $NAME 已删除！"
}

# ------------------------------
# 卸载所有服务
# ------------------------------
uninstall_all() {
    red "即将卸载 WireGuard + WG-Easy..."
    docker rm -f wg-easy 2>/dev/null || true
    rm -rf $CONFIG_DIR
    yellow "执行 apt remove ..."
    apt remove -y wireguard wireguard-tools 2>/dev/null || true

    green "卸载完成！系统已恢复干净。"
}

# ------------------------------
# WG 状态
# ------------------------------
status_menu() {
    docker exec wg-easy /usr/bin/wg show
}

# ------------------------------
# 主菜单
# ------------------------------
while true; do
clear
green "============================================"
green " sevenxuni-lan 一键 WireGuard 虚拟局域网工具"
green "============================================"
echo
echo " 1) 安装 WireGuard + WG-Easy（完整部署）"
echo " 2) 添加客户端"
echo " 3) 删除客户端"
echo " 4) 查看状态（在线客户端 / 流量）"
echo " 5) 卸载所有服务"
echo " 0) 退出"
echo
read -p "请输入选项: " CHOICE

case "$CHOICE" in
    1) install_all ;;
    2) add_client ;;
    3) delete_client ;;
    4) status_menu ;;
    5) uninstall_all ;;
    0) exit 0 ;;
    *) red "无效选项，请重试。" ;;
esac

echo
read -p "按 Enter 返回菜单..." KEY
done
