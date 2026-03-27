#!/bin/bash

# 使用前提：配置好了/etc/wpa_supplicant/wpa_supplicant.conf文件和/etc/udhcpd.conf

# ============================================
# Step 0: Stop networkManager to prevent interference
# ============================================
sudo systemctl stop NetworkManager


# ============================================
# Step 1: Clean up existing processes
# ============================================
IFACE="wlp0s20f3"  # <-- Change to your interface name
P2P_IFACE="p2p-${IFACE}-0"
STATIC_IP="192.168.49.1"

sudo killall udhcpd
sudo wpa_cli -i ${IFACE} terminate -B
sudo wpa_cli -i ${P2P_IFACE} terminate -B
sleep 2


# ============================================
# Step 2: Enable IP forwarding
# ============================================
echo 1 | sudo tee /proc/sys/net/ipv4/ip_forward


# ============================================
# Step 3: Start wpa_supplicant
# ============================================
sudo wpa_supplicant -i ${IFACE} -c Ubuntu22.04_conf/wpa_supplicant.conf -D nl80211 -B

# ============================================
# Step 4: Create P2P Group (become autonomous GO)
# ============================================
sudo wpa_cli -i${IFACE} p2p_group_add

# Wait a moment for the P2P interface to be created
sleep 2

# Verify the P2P interface exists
ip link show ${P2P_IFACE}

# ============================================
# Step 5: Assign static IP to P2P interface
# ============================================
sudo ifconfig ${P2P_IFACE} ${STATIC_IP}

# ============================================
# Step 6: Enable P2P discovery
# ============================================
sudo wpa_cli -i ${P2P_IFACE} p2p_find

# ============================================
# Step 7: List discovered peers (optional)
# ============================================
sudo wpa_cli -i${P2P_IFACE} p2p_peers

# ============================================
# Step 8: Enable WPS Push Button (accept connections)
# ============================================
sudo wpa_cli -i${P2P_IFACE} wps_pbc

# ============================================
# Step 9: Start DHCP server
# ============================================
sudo udhcpd Ubuntu22.04_conf/udhcpd.conf &

echo "Wi-Fi Direct GO is running. Waiting for client connections..."