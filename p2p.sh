#!/bin/bash

# ==========================================================================
# Wi-Fi Direct P2P Group Owner script for Ubuntu 22.04
# This script creates a P2P group as GO while keeping normal Wi-Fi working.
#
# Key Approach:
#   Instead of starting a second wpa_supplicant (which conflicts with
#   NetworkManager's instance), we REUSE the existing wpa_supplicant
#   that NetworkManager already runs. We send P2P commands directly
#   to it via wpa_cli.
#
# Prerequisites:
#   - /etc/wpa_supplicant/wpa_supplicant.conf configured with P2P settings
#   - /etc/udhcpd.conf configured (or use the local one)
#   - Run: sudo cp Ubuntu22.04_conf/ignore-p2p.conf /etc/NetworkManager/conf.d/
#     then: sudo systemctl restart NetworkManager
#     (only needed once)
# ==========================================================================

IFACE="wlp0s20f3"  # <-- Change to your interface name
P2P_IFACE="p2p-${IFACE}-0"
STATIC_IP="192.168.49.1"

# NetworkManager's wpa_supplicant control interface directory
NM_WPA_CTRL_DIR="/var/run/wpa_supplicant"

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
# Step 1: Check that NetworkManager's wpa_supplicant is running
# ============================================
echo "[INFO] Checking for existing wpa_supplicant instance..."
if [ ! -S "${NM_WPA_CTRL_DIR}/${IFACE}" ]; then
    echo "[ERROR] No wpa_supplicant control socket found at ${NM_WPA_CTRL_DIR}/${IFACE}"
    echo "[ERROR] Make sure NetworkManager is running and managing ${IFACE}."
    echo "[INFO] Trying to find wpa_supplicant socket..."
    find /var/run -name "${IFACE}" -type s 2>/dev/null
    exit 1
fi
echo "[OK] Found wpa_supplicant control socket at ${NM_WPA_CTRL_DIR}/${IFACE}"

# ============================================
# Step 2: Clean up existing P2P group (if any)
# ============================================
echo "[INFO] Cleaning up existing P2P state..."
sudo killall udhcpd 2>/dev/null

# Remove any existing P2P group
if ip link show ${P2P_IFACE} > /dev/null 2>&1; then
    echo "[INFO] Removing existing P2P group on ${P2P_IFACE}..."
    sudo wpa_cli -p ${NM_WPA_CTRL_DIR} -i ${IFACE} p2p_group_remove ${P2P_IFACE}
    sleep 2
fi

# ============================================
# Step 3: Configure P2P parameters via wpa_cli
# ============================================
echo "[INFO] Configuring P2P parameters..."
sudo wpa_cli -p ${NM_WPA_CTRL_DIR} -i ${IFACE} set device_name "DIRECT-Linux-CJJ"
sudo wpa_cli -p ${NM_WPA_CTRL_DIR} -i ${IFACE} set device_type "1-0050F204-1"
sudo wpa_cli -p ${NM_WPA_CTRL_DIR} -i ${IFACE} set p2p_go_intent 15

# ============================================
# Step 4: Enable IP forwarding
# ============================================
echo "[INFO] Enabling IP forwarding..."
echo 1 | sudo tee /proc/sys/net/ipv4/ip_forward > /dev/null

# ============================================
# Step 5: Create P2P Group (become autonomous GO)
# ============================================
echo "[INFO] Creating P2P Group as GO..."
RESULT=$(sudo wpa_cli -p ${NM_WPA_CTRL_DIR} -i ${IFACE} p2p_group_add)
echo "[INFO] p2p_group_add result: ${RESULT}"

if echo "${RESULT}" | grep -q "FAIL"; then
    echo "[ERROR] Failed to create P2P group."
    echo "[INFO] Checking P2P device status..."
    sudo wpa_cli -p ${NM_WPA_CTRL_DIR} -i ${IFACE} status
    exit 1
fi

# Wait for the P2P interface to be created
echo "[INFO] Waiting for P2P interface to come up..."
for i in $(seq 1 10); do
    if ip link show ${P2P_IFACE} > /dev/null 2>&1; then
        break
    fi
    sleep 1
done

# Verify the P2P interface exists
if ip link show ${P2P_IFACE} > /dev/null 2>&1; then
    echo "[OK] P2P interface ${P2P_IFACE} created successfully."
else
    echo "[ERROR] P2P interface ${P2P_IFACE} not found! Exiting."
    exit 1
fi

# ============================================
# Step 6: Assign static IP to P2P interface
# ============================================
echo "[INFO] Assigning static IP ${STATIC_IP} to ${P2P_IFACE}..."
sudo ifconfig ${P2P_IFACE} ${STATIC_IP}

# ============================================
# Step 7: Enable P2P discovery
# ============================================
echo "[INFO] Enabling P2P discovery..."
sudo wpa_cli -p ${NM_WPA_CTRL_DIR} -i ${P2P_IFACE} p2p_find

# ============================================
# Step 8: List discovered peers (optional)
# ============================================
sudo wpa_cli -p ${NM_WPA_CTRL_DIR} -i ${P2P_IFACE} p2p_peers

# ============================================
# Step 9: Enable WPS Push Button (accept connections)
# ============================================
echo "[INFO] Enabling WPS PBC for client connections..."
sudo wpa_cli -p ${NM_WPA_CTRL_DIR} -i ${P2P_IFACE} wps_pbc

# ============================================
# Step 10: Start DHCP server
# ============================================
echo "[INFO] Starting DHCP server..."
sudo udhcpd Ubuntu22.04_conf/udhcpd.conf &

echo ""
echo "============================================"
echo " Wi-Fi Direct GO is running!"
echo " Normal Wi-Fi (managed by NetworkManager) is NOT affected."
echo " Waiting for client connections..."
echo "============================================"