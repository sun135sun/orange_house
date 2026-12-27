#!/bin/bash
# 全部採集一次（get_res12 + get_res34 的內容），時間在 cron.sh 設定，也可以手動跑
# 和 get_res12 / get_res34 的鎖是分開的，排程時間要錯開，同一個任務才不會同時採集
# 打容器內的 Apache，不經 Cloudflare / CDN（Cloudflare 約 100 秒沒回應就斷線，採集會被中斷）
rooturl="https://orangeh.aiaaaiii.xyz"

# curl -k -sS --connect-timeout 10 -m 3600 "${rooturl}/api.php/timming/index.html?enforce=1&name=jkun"
# curl -k -sS --connect-timeout 10 -m 3600 "${rooturl}/api.php/timming/index.html?enforce=1&name=jkunsp"
curl -k -sS --connect-timeout 10 -m 3600 "${rooturl}/api.php/timming/index.html?name=vip"
curl -k -sS --connect-timeout 10 -m 3600 "${rooturl}/api.php/timming/index.html?name=ask"
curl -k -sS --connect-timeout 10 -m 3600 "${rooturl}/api.php/timming/index.html?enforce=1&name=naix"
curl -k -sS --connect-timeout 10 -m 3600 "${rooturl}/api.php/timming/index.html?enforce=1&name=yt"
curl -k -sS --connect-timeout 10 -m 3600 "${rooturl}/api.php/timming/index.html?enforce=1&name=bf"
curl -k -sS --connect-timeout 10 -m 3600 "${rooturl}/api.php/timming/index.html?enforce=1&name=xyezy"
