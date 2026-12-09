#!/bin/bash
# 執行一支排程腳本並把輸出寫到 log 檔（cron.sh 產生的排程都經過這支，手動跑也可以用）
# 用法：run.sh 腳本名稱 [參數…]，例如 run.sh get_res12.sh
# log：容器的 /var/log/orangeh-cron/，VPS 上是 ~/php/orange_house/cron_log/（部署時掛進來）
#      一天一支腳本一個檔：2026-12-10_get_res12.log

# log 留幾天，超過的自動刪除
keep_days=30

# 1. flock -n：同一支腳本上一次還沒跑完，這次就跳過並記一行；鎖檔 /tmp/<腳本名稱>.lock 也是 backup_db.sh 用來等其他排程的依據
# 2. 腳本的完整輸出寫進 log 檔；docker compose logs web 只留一行開始 / 結束摘要
# 3. log 檔的擁有者跟著 cron_log 資料夾（VPS 的 SSH 帳號），才能直接看、刪
set -uo pipefail
dir=$(cd "$(dirname "$0")" && pwd)
log_dir=/var/log/orangeh-cron
script=${1:-}
if [ -z "$script" ] || [ ! -x "$dir/$script" ]; then
    echo "用法：$0 腳本名稱 [參數…]（$dir 底下可執行的 .sh）" >&2
    exit 1
fi
shift
name=${script%.sh}

mkdir -p "$log_dir"
log="$log_dir/$(date '+%Y-%m-%d')_${name}.log"
touch "$log"
chown --reference="$log_dir" "$log" 2>/dev/null || true

# 摘要同時寫進 log 檔和 stdout（cron 執行時 stdout 導到 docker logs，手動跑時印在畫面上）
summary() {
    echo "$*" >> "$log"
    echo "$*"
}

exec 9>"/tmp/${name}.lock"
if ! flock -n 9; then
    summary "== $(date '+%F %T') ${script} 略過：上一次還沒跑完"
    exit 0
fi

summary "== $(date '+%F %T') ${script}${*:+ $*} 開始"
start=$(date +%s)
"$dir/$script" "$@" >> "$log" 2>&1
code=$?
summary "== $(date '+%F %T') ${script} 結束（結束碼 ${code}，花了 $(( $(date +%s) - start )) 秒，log：$(basename "$log")）"

find "$log_dir" -maxdepth 1 -name '*.log' -mtime +"$keep_days" -delete 2>/dev/null
exit $code
