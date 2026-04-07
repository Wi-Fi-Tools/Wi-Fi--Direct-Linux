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