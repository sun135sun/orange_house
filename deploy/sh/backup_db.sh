#!/bin/bash
# 資料庫每日備份（執行時間在 cron.sh 設定）
# 備份檔：容器的 /var/backups/orangeh/，VPS 上是 ~/php/orange_house/db_backup/（部署時掛進來），檔名 orangeh-日期-時間.sql.gz
# 還原方式見 readme.md

# 最多留幾份，超過的從最舊的開始刪
keep=3

# 1. 先等其他排程跑完（採集、刪除敏感字都會寫資料庫），最多等 3 小時，等不到就放棄、隔天再備份
# 2. 先寫成暫存檔，成功才改名並刪掉舊的；失敗（例如磁碟滿）時舊備份全部保留
# 3. --no-tablespaces：網站帳號沒有 PROCESS 權限，不加會出現錯誤訊息（表空間資訊這裡用不到）
# 4. 資料表都是 MyISAM，mysqldump 預設會鎖表讓內容一致：備份期間網站可以讀，寫入（點擊數、後台）會等到備份完，所以排在半夜
set -uo pipefail
backup_dir=/var/backups/orangeh
wait_seconds=10800

if [ -r /etc/orangeh-cron.env ]; then
    . /etc/orangeh-cron.env
fi
dbname=${PHP_DATABASE_DATABASE:-orangeh}
mysql_args=(--default-character-set=utf8mb4)
if [ -n "${PHP_DATABASE_HOSTNAME:-}" ]; then
    mysql_args+=(-h "$PHP_DATABASE_HOSTNAME" -P "${PHP_DATABASE_HOSTPORT:-3306}")
fi
if [ -n "${PHP_DATABASE_USERNAME:-}" ]; then
    mysql_args+=(-u "$PHP_DATABASE_USERNAME")
fi
# 密碼用 MYSQL_PWD 傳，不放在指令參數（ps 看得到）
if [ -n "${PHP_DATABASE_PASSWORD:-}" ]; then
    export MYSQL_PWD="$PHP_DATABASE_PASSWORD"
fi

echo "== $(date '+%F %T') backup_db 開始"
mkdir -p "$backup_dir"

# cron.sh 幫每支排程腳本建一個 /tmp/<腳本名稱>.lock，執行中的會鎖住；只等它解鎖、不佔用，不會擋到下一次排程
for lock in /tmp/*.lock; do
    [ -e "$lock" ] || continue
    [ "$lock" = /tmp/backup_db.lock ] && continue
    if ! flock -w "$wait_seconds" "$lock" true; then
        echo "== $(date '+%F %T') backup_db 放棄：${lock} 的排程超過 3 小時還沒結束" >&2
        exit 1
    fi
done

name="orangeh-$(date '+%Y%m%d-%H%M').sql.gz"
tmp="$backup_dir/.${name}.tmp"
if ! mysqldump "${mysql_args[@]}" --quick --triggers --no-tablespaces "$dbname" | gzip -6 > "$tmp"; then
    rm -f "$tmp"
    echo "== $(date '+%F %T') backup_db 失敗，舊的備份都保留" >&2
    exit 1
fi
# 檔案給 db_backup 資料夾的擁有者（VPS 的 SSH 帳號），不然 root 建的檔案沒辦法用 scp 下載；只有擁有者能讀（裡面有後台帳號）
chown --reference="$backup_dir" "$tmp" 2>/dev/null || true
chmod 600 "$tmp"
mv "$tmp" "$backup_dir/$name"
echo "== $(date '+%F %T') backup_db 完成：${name}（$(du -h "$backup_dir/$name" | cut -f1)）"

# 檔名有日期，照名稱排序就是新到舊
ls -1 "$backup_dir"/orangeh-*.sql.gz 2>/dev/null | sort -r | tail -n +$((keep + 1)) | while read -r old; do
    rm -f "$old"
    echo "== 刪除舊備份：$(basename "$old")"
done
