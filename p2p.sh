#!/bin/bash

# ==========================================================================
# Wi-Fi Direct P2P Group Owner script for Ubuntu 22.04
# This script creates a P2P group as GO while keeping normal Wi-Fi working.
#
# Prerequisites:
#   - /etc/wpa_supplicant/wpa_supplicant.conf configured
#   - /etc/udhcpd.conf configured (or use the local one)
#   - Run: sudo cp Ubuntu22.04_conf/ignore-p2p.conf /etc/NetworkManager/conf.d/
#     then: sudo systemctl restart NetworkManager
#     (only needed once)
# ==========================================================================

IFACE="wlp0s20f3"  # <-- Change to your interface name
P2P_IFACE="p2p-${IFACE}-0"
STATIC_IP="192.168.49.1"
WPA_CTRL_DIR="/var/run/wpa_supplicant_p2p"

# ============================================
# Step 0: Ensure NetworkManager ignores P2P interfaces
# ============================================
IGNORE_P2P_CONF="/etc/NetworkManager/conf.d/ignore-p2p.conf"
if [ ! -f "${IGNORE_P2P_CONF}" ]; then
    echo "[INFO] Installing ignore-p2p.conf for NetworkManager..."
    sudo cp Ubuntu22.04_conf/ignore-p2p.conf "${IGNORE_P2P_CONF}"
    sudo systemctl reload NetworkManager
    sleep 2
    echo "[INFO] NetworkManager reloaded. P2P interfaces will be unmanaged."
fi

# ============================================
# Step 1: Clean up existing P2P processes
# ============================================
echo "[INFO] Cleaning up existing P2P processes..."
sudo killall udhcpd 2>/dev/null

# Only terminate our dedicated P2P wpa_supplicant (not NetworkManager's)
if [ -S "${WPA_CTRL_DIR}/${IFACE}" ]; then
    sudo wpa_cli -p ${WPA_CTRL_DIR} -i ${IFACE} terminate 2>/dev/null
    sleep 1
fi
if [ -S "${WPA_CTRL_DIR}/${P2P_IFACE}" ]; then
    sudo wpa_cli -p ${WPA_CTRL_DIR} -i ${P2P_IFACE} terminate 2>/dev/null
    sleep 1
fi

# Clean up stale control interface directory
sudo rm -rf ${WPA_CTRL_DIR}
sleep 1

# ============================================
# Step 2: Enable IP forwarding
# ============================================
echo "[INFO] Enabling IP forwarding..."
echo 1 | sudo tee /proc/sys/net/ipv4/ip_forward > /dev/null

# ============================================
# Step 3: Start a dedicated wpa_supplicant for P2P
# ============================================
# Use a separate control interface directory (-C) to avoid conflicting
# with NetworkManager's own wpa_supplicant instance.

# 如果这里输出失败，关闭networkManager后再尝试，后面再开启
sudo systemctl stop NetworkManager
echo "[INFO] Starting dedicated wpa_supplicant for P2P..."
sudo wpa_supplicant -i ${IFACE} \
    -c Ubuntu22.04_conf/wpa_supplicant.conf \
    -D nl80211 \
    -C ${WPA_CTRL_DIR} \
    -B

sleep 1

# ============================================
# Step 4: Create P2P Group (become autonomous GO)
# ============================================
echo "[INFO] Creating P2P Group as GO..."
sudo wpa_cli -p ${WPA_CTRL_DIR} -i ${IFACE} p2p_group_add

# Wait for the P2P interface to be created
sleep 3

# Verify the P2P interface exists
if ip link show ${P2P_IFACE} > /dev/null 2>&1; then
    echo "[OK] P2P interface ${P2P_IFACE} created successfully."
else
    echo "[ERROR] P2P interface ${P2P_IFACE} not found! Exiting."
    exit 1
fi

# ============================================
# Step 5: Assign static IP to P2P interface
# ============================================
echo "[INFO] Assigning static IP ${STATIC_IP} to ${P2P_IFACE}..."
sudo ifconfig ${P2P_IFACE} ${STATIC_IP}

# ============================================
# Step 6: Enable P2P discovery
# ============================================
echo "[INFO] Enabling P2P discovery..."
sudo wpa_cli -p ${WPA_CTRL_DIR} -i ${P2P_IFACE} p2p_find

# ============================================
# Step 7: List discovered peers (optional)
# ============================================
sudo wpa_cli -p ${WPA_CTRL_DIR} -i ${P2P_IFACE} p2p_peers

# ============================================
# Step 8: Enable WPS Push Button (accept connections)
# ============================================
echo "[INFO] Enabling WPS PBC for client connections..."
sudo wpa_cli -p ${WPA_CTRL_DIR} -i ${P2P_IFACE} wps_pbc

# ============================================
# Step 9: Start DHCP server
# ============================================
echo "[INFO] Starting DHCP server..."
sudo udhcpd Ubuntu22.04_conf/udhcpd.conf &

echo ""
echo "============================================"
echo " Wi-Fi Direct GO is running!"
echo " Normal Wi-Fi (managed by NetworkManager) is NOT affected."
echo " Waiting for client connections..."
echo "============================================"

# 连接建立后，重启networkManager，恢复正常Wi-Fi连接
sudo systemctl start NetworkManager