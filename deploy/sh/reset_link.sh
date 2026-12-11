#!/bin/bash
# 暗链點擊數每日重置：link_remaining_clicks 還原成 link_max_clicks（時間在 cron.sh 設定）
# 沒有重置的話，剩餘點擊數扣到 0 之後 link/jump、jump_pc 就不會再回網址，暗跳等於停掉
# 打容器內的 Apache：來源 IP 是 127.0.0.1，Link.php 的 reset 才會放行（經 Cloudflare / CDN 會被 IP 白名單擋成 403）
# reset 回傳 HTTP 200 但內容是「403」或 code 不是 0 時算失敗，結束碼非 0，log 的「結束碼」看得出來
rooturl="http://127.0.0.1"
status=0

for api in reset_pc reset; do
    res=$(curl -k -sS --connect-timeout 10 -m 600 "${rooturl}/api.php/link/${api}")
    echo "${api}: ${res}"
    case "$res" in
        *'"code":0'*) ;;
        *) status=1 ;;
    esac
done

exit $status
