# 2026-12-01 08:00:00 by RouterOS 7.16
# Cấu hình mẫu tự viết cho e2e tNetKit
/interface bridge
add name=bridge-lan
/ip address
add address=192.0.2.1/24 interface=bridge-lan
/ip dns
set allow-remote-requests=yes servers=192.0.2.53
/ip service
set ftp disabled=yes
set www address=192.0.2.0/24
/snmp
set enabled=yes
/snmp community
set [ find default=yes ] name=e2e-ros-secret
/ip upnp
set enabled=yes
/system identity
set name=router-e2e
