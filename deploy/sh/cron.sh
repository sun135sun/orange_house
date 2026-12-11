#!/bin/bash
# ================= 排程設定（只要改這一段） =================
# 一行一個排程，格式和 crontab 一樣：分 時 日 月 星期 腳本
#   - 腳本寫 deploy/sh 底下的檔名，可以帶參數
#   - 時間是台灣時間（Asia/Taipei）
#   - 行首加 # 就是停用
# 時間寫法範例：
#   0 */8 * * *      每 8 小時（0、8、16 點）
#   0 6,18 * * *     每天 6 點、18 點
#   30 3 * * *       每天 3:30
#   0 4 * * 1        每週一 4 點
# 改完 push 到 dev，部署重建容器後生效；ENV_APP 的 SCHEDULER_ENABLED=true 才會執行
# 執行紀錄在 VPS 的 ~/php/orange_house/cron_log/（一天一支腳本一個檔）
SCHEDULE='
0 1      * * *   get_res.sh
0 9,16 * * *   get_res12.sh
0 7,13,21   * * *   get_res34.sh
0 4      * * *   vod_type_del.sh
0 5      * * *   backup_db.sh
0 0,12   * * *   reset_link.sh
35 0    * * *   hello.sh
'
# ================= 以下不用改 =================

# 容器啟動時由 orangeh-start（deploy/Dockerfile）執行：把上面的設定轉成 /etc/cron.d/orangeh 再啟動 cron
# 1. SCHEDULER_ENABLED 不是 true：什麼都不做
# 2. 每個排程都經過 run.sh：防重疊（flock）、完整輸出寫到 cron_log/、docker compose logs web 留開始 / 結束摘要
# 3. run.sh 本身的錯誤寫到 /proc/1/fd/1（Apache 主程序的 stdout），一樣在 docker compose logs web
# 4. 寫錯的行（欄位不足、腳本不存在）跳過並印出警告，不影響其他排程和網站
set -uo pipefail
dir=$(cd "$(dirname "$0")" && pwd)

case "${SCHEDULER_ENABLED:-false}" in
    true|TRUE|True|1|yes) ;;
    *) echo "SCHEDULER_ENABLED=false：不啟動排程"; exit 0 ;;
esac

# cron 執行的腳本拿不到容器的環境變數，資料庫連線資訊先寫成檔案（只有 root 能讀，裡面有密碼）
(umask 077 && export -p | grep -E '^declare -x PHP_DATABASE_' > /etc/orangeh-cron.env)

{
    echo 'SHELL=/bin/bash'
    echo 'PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin'
    while read -r min hour day month week cmd; do
        if [ -z "$min" ] || [ "${min:0:1}" = "#" ]; then
            continue
        fi
        script=${cmd%% *}
        if [ -z "$script" ] || [ ! -x "$dir/$script" ]; then
            echo "排程設定有誤，已略過：$min $hour $day $month $week $cmd" >&2
            continue
        fi
        echo "$min $hour $day $month $week root $dir/run.sh $cmd > /proc/1/fd/1 2>&1"
    done <<< "$SCHEDULE"
} > /etc/cron.d/orangeh

# 手動重跑這支時 cron 已經在跑，不再開第二個（cron 每分鐘會自己重讀 /etc/cron.d/orangeh）
if ! pgrep -x cron >/dev/null; then
    # 容器重啟（不是重建）時可能留下舊的 pid 檔
    rm -f /var/run/crond.pid
    cron
fi
echo "SCHEDULER_ENABLED=true：已啟動排程"
grep -v '^[A-Z]*=' /etc/cron.d/orangeh | sed "s#root $dir/run.sh ##; s# > /proc/1/fd/1 2>&1##; s#^#  #"
