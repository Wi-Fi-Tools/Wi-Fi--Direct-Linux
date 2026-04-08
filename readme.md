# 不占用wifi的wifi direct连接

过程：
- 配置wpa_supplicant.conf、udhcpd.conf(ignore-p2p.conf不是必须的)
- 允许ip分配-
- 关闭NetworkManager-
- 创建新wpa_supplicant实例(注意对应的运行/var/run路径不要和一开始NetworkManager启动的wpa_supplicant相同)
- p2p连接操作
- 启动dhcp服务器
- 恢复NetworkManager