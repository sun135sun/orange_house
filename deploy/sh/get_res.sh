#!/bin/bash
# 全部採集一次（get_res12 + get_res34 的內容），沒有排程，要手動跑時用
# 打容器內的 Apache，不經 Cloudflare / CDN（Cloudflare 約 100 秒沒回應就斷線，採集會被中斷）
rooturl="http://127.0.0.1"

# curl -k -sS --connect-timeout 10 -m 3600 "${rooturl}/api.php/timming/index.html?enforce=1&name=jkun"
# curl -k -sS --connect-timeout 10 -m 3600 "${rooturl}/api.php/timming/index.html?enforce=1&name=jkunsp"
curl -k -sS --connect-timeout 10 -m 3600 "${rooturl}/api.php/timming/index.html?name=vip"
curl -k -sS --connect-timeout 10 -m 3600 "${rooturl}/api.php/timming/index.html?name=ask"
curl -k -sS --connect-timeout 10 -m 3600 "${rooturl}/api.php/timming/index.html?enforce=1&name=naix"
curl -k -sS --connect-timeout 10 -m 3600 "${rooturl}/api.php/timming/index.html?enforce=1&name=yt"
curl -k -sS --connect-timeout 10 -m 3600 "${rooturl}/api.php/timming/index.html?enforce=1&name=bf"
