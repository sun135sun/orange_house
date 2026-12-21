#!/bin/bash
# 採集：每 8 小時（時間在 cron.sh 設定）
# 打容器內的 Apache，不經 Cloudflare / CDN（Cloudflare 約 100 秒沒回應就斷線，採集會被中斷）
# 要加減採集就加減 curl 那幾行；enforce=1 是不管後台設定的執行時間、直接執行
rooturl="https://orangeh.aiaaaiii.xyz"

curl -k -sS --connect-timeout 10 -m 3600 "${rooturl}/api.php/timming/index.html?enforce=1&name=yt"
curl -k -sS --connect-timeout 10 -m 3600 "${rooturl}/api.php/timming/index.html?enforce=1&name=bf"
curl -k -sS --connect-timeout 10 -m 3600 "${rooturl}/api.php/timming/index.html?enforce=1&name=vip"
