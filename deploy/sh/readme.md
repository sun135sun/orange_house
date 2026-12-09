# 排程腳本

web 容器裡的 cron 執行；ENV_APP（本機是 `deploy/.env`）的 `SCHEDULER_ENABLED=true` 才會開，預設關閉。

## 要改什麼、改哪裡

| 想做的事 | 改哪裡 |
|---|---|
| 改執行時間、加減排程、停用某個排程 | `cron.sh` 最上面的 `SCHEDULE`（格式和 crontab 一樣，行首加 `#` 停用） |
| 加減要採集的定时任务 | `get_res12.sh`、`get_res34.sh` 的 curl 那幾行 |
| 加新的腳本 | 在這個資料夾放新的 `.sh`，再到 `cron.sh` 的 `SCHEDULE` 加一行 |
| 敏感字、分類規則 | `vod_type_del.sh` 的 SQL |

改完 push 到 dev，部署會重建容器，改的東西才生效。

## 目前的排程（台灣時間）

| 腳本 | 做什麼 | 時間 |
|---|---|---|
| `get_res12.sh` | 執行後台定时任务 yt、bf、vip（採集） | 每 8 小時：0、8、16 點 |
| `get_res34.sh` | 執行後台定时任务 ask、naix（採集） | 每 12 小時：6、18 點 |
| `vod_type_del.sh` | 刪除名稱含敏感字的影片、依名稱重新分類、optimize mac_vod | 每天 3 點 |
| `get_res.sh` | 全部採集一次，沒有排程，要手動跑時用 | 不排程 |
| `hello.sh` | 測試排程用，印出 hello world（測完可以刪掉，`cron.sh` 那行也要刪） | 每天 20:30 |

- 定时任务要在後台「系统 → 定时任务」存在、而且是開啟狀態才會執行；`enforce=1` 是不管後台設定的執行時間、直接執行。
- 採集腳本打容器內的 `http://127.0.0.1`，不經 Cloudflare / CDN（Cloudflare 約 100 秒沒回應就斷線）。
- `vod_type_del.sh` 用容器的 `PHP_DATABASE_*` 環境變數連資料庫（和網站同一組帳號），不用另外設定。
- 同一支腳本上一次還沒跑完時，這一次會跳過。
- 腳本在容器裡的位置是 `/usr/local/lib/orangeh-sh/`（不在網站目錄，外面下載不到）。

## 在 VPS 上看結果、手動執行

```bash
cd ~/php/orange_house/source/deploy
docker compose logs web | grep -A5 SCHEDULER                            # 啟動時印出的排程表
docker compose logs -f web | grep -v '"GET'                             # 排程執行的輸出
docker exec orangeh_web /usr/local/lib/orangeh-sh/get_res12.sh          # 手動跑一次
```
