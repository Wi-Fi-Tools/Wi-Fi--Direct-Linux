# Ubuntu 22.04 Wi-Fi Direct 实施方案

## 一、项目概述

本项目 **Wifi-Direct-on-Linux** 实现了在 Linux 设备上通过 Wi-Fi Direct（也称 Wi-Fi P2P）技术，让 Linux 设备作为 **GO（Group Owner，组拥有者）**，使其他支持 Wi-Fi Direct 的设备（如 Android 手机、平板等）能够发现并连接到该 Linux 设备，并通过 DHCP 自动获取 IP 地址，从而建立点对点的无线网络连接。

### 核心架构

```
┌─────────────────────────┐          Wi-Fi Direct (P2P)          ┌──────────────────────┐
│   Ubuntu 22.04 (GO)     │ ◄──────────────────────────────────► │  Client Device       │
│                         │                                      │  (Android/Other)     │
│  wpa_supplicant         │    1. P2P Discovery (p2p_find)       │                      │
│  wpa_cli                │    2. WPS PBC Authorization          │                      │
│  udhcpd (DHCP Server)  │    3. DHCP IP Assignment             │                      │
└─────────────────────────┘                                      └──────────────────────┘
```

### 项目文件结构

| 文件 | 说明 |
|------|------|
| `wifid.py` | 主脚本，包含配置文件部署、启动 GO 的核心逻辑 |
| `conf/wpa_supplicant.conf` | wpa_supplicant 配置文件，设定 P2P 参数（GO intent、监听信道等） |
| `conf/dhcpd.conf` | ISC DHCP Server 配置文件（Fedora 使用） |
| `conf/udhcpd.conf` | BusyBox udhcpd 配置文件（Ubuntu 使用） |

### 工作流程

```mermaid
sequenceDiagram
    participant GO as Ubuntu 22.04 (GO)
    participant Client as Client Device

    GO->>GO: 1. Kill existing wpa/dhcp processes
    GO->>GO: 2. Enable kernel IP forwarding
    GO->>GO: 3. Start wpa_supplicant with P2P config
    GO->>GO: 4. Execute p2p_group_add (become autonomous GO)
    GO->>GO: 5. Assign static IP to p2p interface
    GO->>GO: 6. Execute p2p_find (enable discovery)
    GO->>GO: 7. Execute wps_pbc (accept connections)
    GO->>GO: 8. Start udhcpd (DHCP server)
    Client->>GO: 9. Discover GO via Wi-Fi Direct
    Client->>GO: 10. Connect via WPS Push Button
    GO->>Client: 11. Assign IP via DHCP
    Note over GO,Client: P2P Connection Established
```

---

## 二、环境准备（Ubuntu 22.04）

### 2.1 硬件要求

- 一块支持 **Wi-Fi Direct (P2P)** 的无线网卡
- 验证方法：

```bash
# Check if your Wi-Fi adapter supports P2P
iw phy | grep -i "p2p"
```

输出中应包含 `P2P-device`、`P2P-GO`、`P2P-client` 等字样，表示硬件支持 Wi-Fi Direct。

如果没有输出，说明你的无线网卡不支持 Wi-Fi Direct，需要更换支持的网卡（如 Atheros、Intel 系列大部分网卡均支持）。

### 2.2 安装依赖软件包

```bash
sudo apt update
sudo apt install -y wpasupplicant net-tools udhcpd python3
```

| 软件包 | 说明 |
|--------|------|
| `wpasupplicant` | 提供 `wpa_supplicant` 和 `wpa_cli`，用于管理 Wi-Fi P2P 连接 |
| `net-tools` | 提供 `ifconfig` 命令，用于配置网络接口 |
| `udhcpd` | 轻量级 DHCP 服务器（BusyBox 工具），为连接的客户端分配 IP |
| `python3` | 运行主脚本 `wifid.py` |

### 2.3 确认无线接口名称

```bash
# List wireless interfaces
iw dev
```

Ubuntu 22.04 中常见的无线接口名称为 `wlan0` 或 `wlp*s*`（如 `wlp2s0`）。记下你的接口名称，后续配置需要用到。

---

## 三、配置文件详解与适配

### 3.1 wpa_supplicant.conf

此文件是 Wi-Fi Direct 的核心配置，定义了 P2P 行为参数。

**文件路径**：`/etc/wpa_supplicant.conf`

```ini
# /etc/wpa_supplicant.conf

ctrl_interface=/var/run/wpa_supplicant
update_config=1

ap_scan=1

# Device name displayed to other P2P devices
device_name=ubuntu-go
device_type=1-0050F204-1

# GO Intent: 0-15, higher value = stronger preference to become GO
# Set to 15 to ensure this device always becomes GO
p2p_go_intent=15

# P2P channel configuration
# Channel 1 (2.4GHz) for maximum compatibility
p2p_listen_reg_class=81
p2p_listen_channel=1
p2p_oper_reg_class=81
p2p_oper_channel=1
```

**关键参数说明**：

| 参数 | 值 | 说明 |
|------|----|------|
| `ctrl_interface` | `/var/run/wpa_supplicant` | wpa_cli 与 wpa_supplicant 通信的控制接口路径 |
| `p2p_go_intent` | `15` | GO 意愿值，设为最大值 15 确保本设备始终成为 GO |
| `device_name` | `ubuntu-go` | 其他设备发现时显示的名称，可自定义 |
| `p2p_listen_channel` | `1` | P2P 监听信道，使用信道 1 兼容性最好 |
| `p2p_oper_channel` | `1` | P2P 操作信道 |

### 3.2 udhcpd.conf

此文件配置 DHCP 服务器，为连接的客户端设备分配 IP 地址。

**文件路径**：`/etc/udhcpd.conf`

```ini
# /etc/udhcpd.conf

# IP lease range for connected clients
start       192.168.49.20
end         192.168.49.50

# The P2P interface name (will be created after p2p_group_add)
# Adjust based on your wireless interface name
interface   p2p-wlan0-0

# DNS servers
opt     dns     8.8.8.8 8.8.4.4

# Subnet mask
option  subnet  255.255.255.0

# Default gateway (GO's static IP)
opt     router  192.168.49.1

# Lease time in seconds (10 days)
option  lease   864000
```

> **注意**：如果你的无线接口不是 `wlan0`，需要将 `interface` 修改为 `p2p-<你的接口名>-0`，例如接口为 `wlp2s0` 则改为 `p2p-wlp2s0-0`。

### 3.3 IP 地址规划

本方案使用 `192.168.49.0/24` 网段（Wi-Fi Direct 标准推荐网段）：

| 角色 | IP 地址 | 说明 |
|------|---------|------|
| GO (Ubuntu) | `192.168.49.1` | 静态分配给 P2P 接口 |
| Client DHCP Range | `192.168.49.20` ~ `192.168.49.50` | 客户端通过 DHCP 自动获取 |
| Subnet Mask | `255.255.255.0` | 子网掩码 |
| Gateway | `192.168.49.1` | 网关指向 GO |

---

## 四、具体实施步骤

### 4.1 克隆项目

```bash
cd ~
git clone https://github.com/<repo>/Wifi-Direct-on-Linux.git
cd Wifi-Direct-on-Linux
```

### 4.2 修改配置文件

#### 步骤 1：修改 wpa_supplicant.conf

编辑 `conf/wpa_supplicant.conf`，将 `device_name` 改为你想要的名称：

```bash
nano conf/wpa_supplicant.conf
```

```ini
device_name=ubuntu-go
```

#### 步骤 2：修改 udhcpd.conf

编辑 `conf/udhcpd.conf`，使用合理的 IP 网段和正确的接口名：

```bash
nano conf/udhcpd.conf
```

```ini
start       192.168.49.20
end         192.168.49.50
interface   p2p-wlan0-0    # Replace wlan0 with your actual interface name
opt     dns     8.8.8.8 8.8.4.4
option  subnet  255.255.255.0
opt     router  192.168.49.1
option  lease   864000
```

#### 步骤 3：部署配置文件

```bash
sudo cp conf/wpa_supplicant.conf /etc/wpa_supplicant.conf
sudo cp conf/udhcpd.conf /etc/udhcpd.conf
```

或者使用脚本自动部署：

```bash
sudo python3 -c "import wifid; wifid.setup_conf_files()"
```

### 4.3 停止可能冲突的服务

Ubuntu 22.04 默认使用 NetworkManager 管理网络，可能与 wpa_supplicant 冲突，需要临时处理：

```bash
# Option A: Stop NetworkManager entirely (will lose all network connections)
sudo systemctl stop NetworkManager

# Option B (Recommended): Only unmanage the Wi-Fi interface
# Edit /etc/NetworkManager/NetworkManager.conf and add:
# [keyfile]
# unmanaged-devices=interface-name:wlan0
sudo systemctl restart NetworkManager
```

### 4.4 手动执行（推荐先手动验证）

以下是逐步手动执行的命令，方便排查问题：

```bash
# ============================================
# Step 1: Clean up existing processes
# ============================================
IFACE="wlan0"  # <-- Change to your interface name
P2P_IFACE="p2p-${IFACE}-0"
STATIC_IP="192.168.49.1"

sudo killall udhcpd 2>/dev/null
sudo wpa_cli -i ${IFACE} terminate -B 2>/dev/null
sudo wpa_cli -i ${P2P_IFACE} terminate -B 2>/dev/null
sleep 2

# ============================================
# Step 2: Enable IP forwarding
# ============================================
echo 1 | sudo tee /proc/sys/net/ipv4/ip_forward

# ============================================
# Step 3: Start wpa_supplicant
# ============================================
sudo wpa_supplicant -d -Dnl80211 -c /etc/wpa_supplicant.conf -i${IFACE} -B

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
sudo udhcpd /etc/udhcpd.conf &

echo "Wi-Fi Direct GO is running. Waiting for client connections..."
```

### 4.5 使用 Python 脚本执行

修改 `wifid.py` 中的参数后直接运行：

```bash
sudo python3 -c "
import wifid
wifid.setup_conf_files()
try:
    wifid.start_as_go_ubuntu(str_interface='wlan0', str_static_ip_addr_for_p2p='192.168.49.1')
except ConnectionError as e:
    print(f'Error: {e}')
"
```

> **注意**：将 `wlan0` 替换为你实际的无线接口名称。

---

## 五、客户端连接方法

### 5.1 Android 设备连接

1. 打开 Android 设备的 **设置 → Wi-Fi → Wi-Fi Direct**（或高级设置中的 Wi-Fi 直连）
2. 搜索可用设备，应能看到名为 `ubuntu-go`（或你自定义的 `device_name`）的设备
3. 点击连接，使用 **WPS Push Button** 方式配对
4. 连接成功后，Android 设备将通过 DHCP 自动获取 `192.168.49.20~50` 范围内的 IP 地址

### 5.2 验证连接

在 Ubuntu GO 端验证：

```bash
# Check connected peers
sudo wpa_cli -i p2p-wlan0-0 all_sta

# Check DHCP leases
cat /var/lib/misc/udhcpd.leases 2>/dev/null || echo "No leases file yet"

# Ping the client (replace with actual client IP)
ping 192.168.49.20
```

---

## 六、常见问题与排查

### 6.1 P2P 接口未创建

**症状**：执行 `p2p_group_add` 后看不到 `p2p-wlan0-0` 接口

**排查**：
```bash
# Check wpa_supplicant logs
sudo journalctl -u wpa_supplicant -n 50

# Verify P2P support
iw phy | grep -A 5 "P2P"

# Check if the driver supports nl80211
iw dev
```

**可能原因**：
- 无线网卡不支持 P2P
- 驱动不兼容，尝试更新内核或驱动
- NetworkManager 占用了接口

### 6.2 客户端无法发现 GO

**排查**：
```bash
# Ensure p2p_find is running
sudo wpa_cli -i p2p-wlan0-0 p2p_find

# Check if WPS PBC is active
sudo wpa_cli -i p2p-wlan0-0 wps_pbc

# Try a different channel (edit wpa_supplicant.conf)
# Some devices work better on channel 6 or 11
```

### 6.3 客户端连接后无法获取 IP

**排查**：
```bash
# Check if udhcpd is running
ps aux | grep udhcpd

# Check udhcpd config
cat /etc/udhcpd.conf

# Verify the interface name in udhcpd.conf matches the actual P2P interface
ip link | grep p2p

# Restart udhcpd
sudo killall udhcpd
sudo udhcpd /etc/udhcpd.conf &
```

### 6.4 Ubuntu 22.04 特有问题

**问题：`ifconfig` 命令不可用**

Ubuntu 22.04 可能未预装 `net-tools`：
```bash
sudo apt install net-tools
```

或者使用 `ip` 命令替代：
```bash
# Instead of: sudo ifconfig p2p-wlan0-0 192.168.49.1
sudo ip addr add 192.168.49.1/24 dev p2p-wlan0-0
sudo ip link set p2p-wlan0-0 up
```

**问题：wpa_supplicant 已被 systemd 管理**

```bash
# Stop the system-managed wpa_supplicant
sudo systemctl stop wpa_supplicant
sudo systemctl disable wpa_supplicant

# Then start manually as described above
```

---

## 七、一键启动脚本（推荐）

为了简化操作，可以创建一个一键启动脚本：

```bash
#!/bin/bash
# start_wifi_direct.sh - Start Wi-Fi Direct GO on Ubuntu 22.04

set -e

# ========== Configuration ==========
IFACE="${1:-wlan0}"                    # Wi-Fi interface (default: wlan0)
STATIC_IP="${2:-192.168.49.1}"         # GO static IP
P2P_IFACE="p2p-${IFACE}-0"
# ====================================

echo "[*] Starting Wi-Fi Direct GO on interface: ${IFACE}"

# Cleanup
echo "[1/8] Cleaning up existing processes..."
sudo killall udhcpd 2>/dev/null || true
sudo wpa_cli -i ${IFACE} terminate -B 2>/dev/null || true
sudo wpa_cli -i ${P2P_IFACE} terminate -B 2>/dev/null || true
sleep 2

# Enable IP forwarding
echo "[2/8] Enabling IP forwarding..."
echo 1 | sudo tee /proc/sys/net/ipv4/ip_forward > /dev/null

# Start wpa_supplicant
echo "[3/8] Starting wpa_supplicant..."
sudo wpa_supplicant -Dnl80211 -c /etc/wpa_supplicant.conf -i${IFACE} -B

# Create P2P group
echo "[4/8] Creating P2P group (becoming GO)..."
sudo wpa_cli -i${IFACE} p2p_group_add
sleep 2

# Assign static IP
echo "[5/8] Assigning static IP ${STATIC_IP} to ${P2P_IFACE}..."
sudo ip addr add ${STATIC_IP}/24 dev ${P2P_IFACE} 2>/dev/null || \
    sudo ifconfig ${P2P_IFACE} ${STATIC_IP}

# Enable discovery
echo "[6/8] Enabling P2P discovery..."
sudo wpa_cli -i ${P2P_IFACE} p2p_find

# Enable WPS PBC
echo "[7/8] Enabling WPS Push Button..."
sudo wpa_cli -i${P2P_IFACE} wps_pbc

# Start DHCP server
echo "[8/8] Starting DHCP server..."
sudo udhcpd /etc/udhcpd.conf &

echo ""
echo "=========================================="
echo " Wi-Fi Direct GO is READY!"
echo " Device Name: $(grep device_name /etc/wpa_supplicant.conf | cut -d= -f2)"
echo " GO IP: ${STATIC_IP}"
echo " P2P Interface: ${P2P_IFACE}"
echo " DHCP Range: 192.168.49.20 - 192.168.49.50"
echo "=========================================="
echo ""
echo "Clients can now discover and connect via Wi-Fi Direct."
echo "Press Ctrl+C to stop (then run: sudo killall udhcpd wpa_supplicant)"
```

**使用方法**：

```bash
# Make executable
chmod +x start_wifi_direct.sh

# Run with default interface (wlan0)
sudo ./start_wifi_direct.sh

# Run with custom interface
sudo ./start_wifi_direct.sh wlp2s0

# Run with custom interface and IP
sudo ./start_wifi_direct.sh wlp2s0 192.168.49.1
```

---

## 八、停止 Wi-Fi Direct

```bash
#!/bin/bash
# stop_wifi_direct.sh - Stop Wi-Fi Direct GO

IFACE="${1:-wlan0}"
P2P_IFACE="p2p-${IFACE}-0"

echo "[*] Stopping Wi-Fi Direct..."
sudo killall udhcpd 2>/dev/null || true
sudo wpa_cli -i ${P2P_IFACE} p2p_group_remove ${P2P_IFACE} 2>/dev/null || true
sudo wpa_cli -i ${IFACE} terminate -B 2>/dev/null || true

# Restart NetworkManager if needed
sudo systemctl start NetworkManager 2>/dev/null || true

echo "[*] Wi-Fi Direct stopped."
```

---

## 九、总结

| 步骤 | 操作 | 命令/工具 |
|------|------|-----------|
| 1 | 检查硬件支持 | `iw phy \| grep P2P` |
| 2 | 安装依赖 | `apt install wpasupplicant net-tools udhcpd` |
| 3 | 部署配置文件 | 复制 `wpa_supplicant.conf` 和 `udhcpd.conf` 到 `/etc/` |
| 4 | 停止冲突服务 | 停止 NetworkManager 或设置 unmanaged |
| 5 | 启动 GO | 运行 `start_wifi_direct.sh` 或 `wifid.py` |
| 6 | 客户端连接 | 在客户端设备上搜索 Wi-Fi Direct 并连接 |
| 7 | 验证 | `wpa_cli all_sta` / `ping` 测试 |

本方案基于项目原有的 `start_as_go_ubuntu()` 函数逻辑，针对 Ubuntu 22.04 进行了 IP 网段合理化、接口名适配、依赖安装、冲突服务处理等方面的优化，可直接在 Ubuntu 22.04 环境中实施部署。
