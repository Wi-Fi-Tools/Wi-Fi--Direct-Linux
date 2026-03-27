# 技术方案选型

基于Wi-Fi Direct 方式，实现无感连接，且不占用双方原本的Wi-Fi

# 可行性分析

- Android支持Wi-Fi Direct
- Linux支持Wi-Fi Direct

# Linux端实现细节

目前的demo是以脚本的形式呈现，后续考虑如何使用代码进行自动化

核心工具：
- wpa_supplicant: 提供Wi-Fi相关服务，需要提供wpa_supplicant.conf配置
- wpa_cli: 执行具体的Wi-Fi相关操作
- udhcpd: 提供dhcp服务，为连接的设备分配ip，需要提供udhcpd.conf配置

**注：目前的实现细节、流程相当复杂，具体的配置流程、脚本指令不一一列出，考虑全程用代码自动化配置**

# 时序图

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