# 需求文档

脚本p2p.sh是用于在Ubuntu22.04中创建一个p2p group，且作为group owner，运行Android设备接入。但是现在有一个问题，这样操作会使原本连接到的Wi-Fi不能使用，因为networkManager被停用了，违背了通过p2p连接后台传输数据，同时用户正常使用Wi-Fi的需求。而Android端的p2p连接操作不会影响原本的Wi-Fi。分析问题，并给出解决方案。