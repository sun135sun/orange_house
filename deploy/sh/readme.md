# 排程腳本

web 容器裡的 cron 執行；ENV_APP（本機是 `deploy/.env`）的 `SCHEDULER_ENABLED=true` 才會開，預設關閉。

## 要改什麼、改哪裡

| 想做的事 | 改哪裡 |
|---|---|
| 改執行時間、加減排程、停用某個排程 | `cron.sh` 最上面的 `SCHEDULE`（格式和 crontab 一樣，行首加 `#` 停用） |
| 加減要採集的定时任务 | `get_res12.sh`、`get_res34.sh` 的 curl 那幾行 |
| 加新的腳本 | 在這個資料夾放新的 `.sh`（要有執行權限），再到 `cron.sh` 的 `SCHEDULE` 加一行 |
| log 留幾天 | `run.sh` 的 `keep_days` |
| 備份留幾份 | `backup_db.sh` 的 `keep` |
| 敏感字、分類規則 | `vod_type_del.sh` 的 SQL |

改完 push 到 dev，部署會重建容器，改的東西才生效。

## 目前的排程（台灣時間）

| 腳本 | 做什麼 | 時間 |
|---|---|---|
| `get_res.sh` | 全部採集一次（get_res12 + get_res34 的內容）；其中 vip、ask 沒帶 `enforce=1`，後台定时任务的「執行時間」沒包含 1 點就會跳過 | 每天 1 點 |
| `get_res12.sh` | 執行後台定时任务 yt、bf、vip（採集） | 每天 9、16 點 |
| `get_res34.sh` | 執行後台定时任务 ask、naix（採集） | 每天 7、13、21 點 |
| `vod_type_del.sh` | 刪除名稱含敏感字的影片、依名稱重新分類、optimize mac_vod | 每天 4 點 |
| `backup_db.sh` | 資料庫備份成 .sql.gz，最多留 3 份（份數改 `keep=3`）；會先等其他排程跑完 | 每天 5 點 |
| `reset_link.sh` | 暗链點擊數重置（`api.php/link/reset_pc`、`reset`，剩餘點擊數還原成上限）；取代舊的 `sh_work/reset_url.sh` | 每 12 小時：0、12 點 |
| `hello.sh` | 測試排程用，印出 hello world（測完可以刪掉，`cron.sh` 那行也要刪） | 每天 20:43 |

- 定时任务要在後台「系统 → 定时任务」存在、而且是開啟狀態才會執行；`enforce=1` 是不管後台設定的執行時間、直接執行。
- 採集腳本打容器內的 `http://127.0.0.1`，不經 Cloudflare / CDN（Cloudflare 約 100 秒沒回應就斷線）。
- `vod_type_del.sh` 用容器的 `PHP_DATABASE_*` 環境變數連資料庫（和網站同一組帳號），不用另外設定。
- 同一支腳本上一次還沒跑完時，這一次會跳過（`run.sh` 處理，會記在 log）。不同腳本之間不互鎖：get_res.sh 和 get_res12 / get_res34 採的是同一批任務，時間要錯開，不要讓它們同時在跑。
- 腳本在容器裡的位置是 `/usr/local/lib/orangeh-sh/`（不在網站目錄，外面下載不到）。

## 查排程的 log

每次執行的完整輸出寫在 VPS 的 `~/php/orange_house/cron_log/`，一天一支腳本一個檔，留 30 天（天數改 `run.sh` 的 `keep_days`）：

```
~/php/orange_house/cron_log/
  2026-12-10_get_res12.log
  2026-12-10_vod_type_del.log
  2026-12-10_backup_db.log
  2026-12-10_hello.log
```

```bash
cd ~/php/orange_house/cron_log
ls -lt | head                      # 最近有哪些 log
cat 2026-12-10_hello.log           # 看某一天某支腳本
grep "結束" *.log | tail           # 每次執行的結束碼和花多久（結束碼 0 = 成功）
tail -f $(date +%F)_get_res12.log  # 即時看正在跑的採集
```

- 每次執行的開頭、結尾各一行：`== 時間 腳本 開始`、`== 時間 腳本 結束（結束碼 0，花了 N 秒）`；上一次還沒跑完時會記一行「略過」。
- `docker compose logs web` 也會留開始 / 結束摘要；排程表要看 `docker compose logs web | grep -A6 SCHEDULER`（容器啟動時印的）或 `docker exec orangeh_web cat /etc/cron.d/orangeh`。

## 手動執行

用 `run.sh` 跑，輸出一樣會寫進 cron_log/：

```bash
docker exec orangeh_web /usr/local/lib/orangeh-sh/run.sh get_res12.sh
docker exec orangeh_web /usr/local/lib/orangeh-sh/run.sh backup_db.sh
```

## 資料庫備份與還原

- 備份在 VPS 的 `~/php/orange_house/db_backup/`，檔名 `orangeh-日期-時間.sql.gz`，只有 SSH 帳號能讀，可以直接 scp 下載。
- 備份前會等其他排程跑完（最多 3 小時）；備份失敗（例如磁碟滿）時舊的備份不會被刪。
- 備份期間網站可以看，寫入（點擊數、後台操作）會等到備份完，所以排在清晨 5 點（1 點的全部採集、4 點的刪除敏感字之後）。
- 還原（會覆蓋目前的資料，先確定要用哪一份）：

```bash
cd ~/php/orange_house/source/deploy
zcat ../../db_backup/orangeh-20261210-0400.sql.gz | docker exec -i orangeh_mysql sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" "$MYSQL_DATABASE"'
```
