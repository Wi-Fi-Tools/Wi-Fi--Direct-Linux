# 问题描述

## networkManager管理情况查看

```shell
nmcli device                                                                                                   ─╯
DEVICE             TYPE      STATE                   CONNECTION        
wlp0s20f3          wifi      connected               Tencent-GuestWiFi 
utun7              tun       connected (externally)  utun7             
lo                 loopback  unmanaged               --                
p2p-dev-wlp0s20f3  wifi-p2p  unmanaged               --                

```

p2p-dev-wlpos20f3确实没有被管理，但是执行到下面指令输出

```shell
sudo wpa_supplicant -i ${IFACE} \                                                                              ─╯
    -c /etc/wpa_supplicant/wpa_supplicant.conf \ 
    -D nl80211 \
    -C ${WPA_CTRL_DIR} \
    -B
Successfully initialized wpa_supplicant
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: kernel reports: Match already configured
nl80211: Could not set interface 'p2p-dev-wlp0s20' UP
nl80211: deinit ifname=p2p-dev-wlp0s20 disabled_11b_rates=0
p2p-dev-wlp0s20: Failed to initialize driver interface
p2p-dev-wlp0s20: CTRL-EVENT-DSCP-POLICY clear_all
P2P: Failed to enable P2P Device interface

```

后续执行fail
```shell
sudo wpa_cli -p ${WPA_CTRL_DIR} -i ${IFACE} p2p_group_add
FAIL
```

但是如果把NetworkManager关了，则如下
```shell
sudo wpa_cli -p ${WPA_CTRL_DIR} -i ${IFACE} terminate 2>/dev/null
sudo systemctl stop NetworkManager
sudo wpa_supplicant -i ${IFACE} \                                                                              ─╯
    -c /etc/wpa_supplicant/wpa_supplicant.conf \
    -D nl80211 \
    -C ${WPA_CTRL_DIR} \
    -B
Successfully initialized wpa_supplicant
```

则输出成功

我现在的解决方案是在
```shell
sudo wpa_supplicant -i ${IFACE} \                                                                              ─╯
    -c /etc/wpa_supplicant/wpa_supplicant.conf \
    -D nl80211 \
    -C ${WPA_CTRL_DIR} \
    -B
```
之前先关闭了NetworkManager，执行成功后再恢复，但是不符合业务逻辑

## 问题根因分析

根本原因：**NetworkManager 自身运行了一个 wpa_supplicant 实例**来管理 `wlp0s20f3` 接口。脚本尝试在同一个物理接口上启动第二个 wpa_supplicant 时，两个进程争抢同一个 nl80211 接口，导致冲突。

- `Match already configured` = NetworkManager 的 wpa_supplicant 已注册了 nl80211 match 规则
- `Could not set interface UP` = P2P 虚拟设备无法启动，底层接口被占用
- `ignore-p2p.conf` 只让 NM 不管理 `p2p-*` 接口，但 NM 仍通过自己的 wpa_supplicant 控制底层物理接口

## 解决方案

**复用 NetworkManager 已有的 wpa_supplicant 实例**，不再启动第二个 wpa_supplicant。

通过 `wpa_cli -p /var/run/wpa_supplicant -i wlp0s20f3` 直接向 NM 的 wpa_supplicant 发送 P2P 命令（如 `p2p_group_add`），避免两个 wpa_supplicant 实例冲突。

已更新 `p2p.sh` 脚本实现此方案。