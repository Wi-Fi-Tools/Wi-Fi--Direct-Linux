# 核心配置：完成udhcpd和wpa_supplicant的配置，启动p2p模式，并分配静态IP地址

IFACE="wlp0s20f3"  # <-- Change to your interface name
P2P_IFACE="p2p-${IFACE}-0"
STATIC_IP="192.168.49.1"
WPA_CTRL_DIR="/var/run/wpa_supplicant_p2p"

sudo killall udhcpd 2>/dev/null
sudo rm -rf ${WPA_CTRL_DIR}
echo 1 | sudo tee /proc/sys/net/ipv4/ip_forward > /dev/null
sudo systemctl stop NetworkManager
sudo wpa_supplicant -i ${IFACE} \
    -c /etc/wpa_supplicant/wpa_supplicant.conf \
    -D nl80211 \
    -C ${WPA_CTRL_DIR} \
    -B
sudo wpa_cli -p ${WPA_CTRL_DIR} -i ${IFACE} p2p_group_add
sudo ifconfig ${P2P_IFACE} ${STATIC_IP}
sudo wpa_cli -p ${WPA_CTRL_DIR} -i ${P2P_IFACE} p2p_find
sudo wpa_cli -p ${WPA_CTRL_DIR} -i ${P2P_IFACE} wps_pbc
sudo udhcpd /etc/udhcpd.conf