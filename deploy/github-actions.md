# GitHub Actions 部署（dev）

workflow：`.github/workflows/deploy-app.yml`

流程：push 到 `dev`（或在 Actions 頁手動執行）→ 經 Tailscale 連到 VPS → SSH 上傳程式到 `/home/<SSH_USER>/php/orange_house/source/` → 把 `ENV_APP` 寫成 `source/deploy/.env` → 在 `source/deploy/` 建置映像、把 repo 的 `upload/` 補進 `data/upload/`、`docker compose up -d` → 確認 `/mnimninminmi/` 回 200。

只改 `说明文档/`、`sh_work/`、`*.md` 的 push 不會觸發部署。

## 1. GitHub Secrets（Settings → Secrets and variables → Actions → Secrets）

| 名稱 | 內容 |
|---|---|
| `AI_OAUTH_CLIENT_ID` | Tailscale OAuth client ID（要能發 `tag:ci`） |
| `AI_OAUTH_SECRET` | Tailscale OAuth secret |
| `AI_OAUTH_IP` | VPS 在 tailnet 裡的 IP，SSH 連這個 |
| `AI_VPS` | SSH 設定，一行一個：`SSH_USER=...`、`SSH_PORT=...`（可省略，預設 22）、`SSH_KEY=` 接私鑰全文（含 `-----BEGIN ... KEY-----` 頭尾） |
| `SSH_KNOWN_HOSTS` | 選填。VPS 主機指紋（`ssh-keyscan -p <port> <tailnet IP>` 的輸出）；沒設會每次 keyscan，無法防假主機 |
| `ENV_APP` | `deploy/.env` 的完整內容，照 `deploy/.env.example` 改 |

### ENV_APP 建議

- `MYSQL_PORT=127.0.0.1:3308`：只讓 VPS 本機連 MySQL；沒綁 127.0.0.1 部署時會出 warning
- `MYSQL_PASSWORD`、`MYSQL_ROOT_PASSWORD`：換掉範本的預設密碼（只在第一次建立資料庫時生效）
- `WEB_PORT=127.0.0.1:9980`：前面有 nginx 時只綁 127.0.0.1，外面不能繞過 nginx 直接連；沒綁 127.0.0.1 部署時會出 warning
- `PHP_ADMIN_ALLOWED_IPS`：可以進後台的 IP（自己的對外 IP），逗號分隔；建議保留 `172.30.82.1`，VPS 主機上執行 `sh_work/reset_url.sh` 這類直接連 port 的腳本才不會被擋
- `PHP_APP_DEBUG=false`
- `SCHEDULER_ENABLED`：web 容器裡的排程（採集、刪除敏感字）開關，預設 `false`；排程表和腳本見 `deploy/sh/readme.md`
- `KEEP_ADMIN_CONFIG`：後台系統設定以哪邊為主，預設 `false`（以 repo 為主）；說明見下面「注意」
- `DOCKER_SUBNET` / `DOCKER_GATEWAY`：和 VPS 上其他 Docker 網路衝突時才改

## 2. VPS 準備（一次性）

1. 已加入 tailnet，Tailscale ACL 允許 `tag:ci` 連 SSH port。
2. `AI_VPS` 的帳號可以執行 `docker`（在 `docker` 群組），有 `docker compose` v2 plugin。
3. Dockerfile 用了 BuildKit 語法（`COPY <<EOF`），VPS 的 Docker 要能用 BuildKit 建置（有 buildx plugin）。基底映像 `ghcr.io/sun135sun/php:7.4-apache-patched` 每次部署都會 `--pull`，GHCR 套件要是 public（VPS 沒有 docker login），改成 private 部署會失敗。
4. **第一次部署前**，把資料庫備份放到 `~/php/orange_house/db/db_mysql_data.sql`（約 1.3GB，不在 git 裡）：
   ```bash
   ssh <vps> 'mkdir -p ~/php/orange_house/db'
   scp deploy/db/db_mysql_data.sql <vps>:~/php/orange_house/db/
   ```
   沒放的話第一次部署會直接失敗並提示。第一次部署會匯入這個檔，可能要一小時以上；之後資料庫存在 Docker volume `orangeh_mysql_data`，不再匯入，SQL 檔可以刪。

## 3. 注意

- VPS 目錄 `~/php/orange_house/`：`source/` 每次部署整個換掉；`db/` 放第一次匯入的 SQL；`data/upload/` 是網站的 `upload/`；`data/extra/`、`data/player/`、`data/files/` 是 `KEEP_ADMIN_CONFIG=true` 時的後台設定。`db_backup/` 是資料庫每日備份（`SCHEDULER_ENABLED=true` 才會備份，最多 3 份）；`cron_log/` 是排程的執行紀錄（留 30 天），說明見 `deploy/sh/readme.md`。
- 後台改的設定檔依 ENV_APP 的 `KEEP_ADMIN_CONFIG`，包含：
  - `application/extra/*.php`（系統設定、採集分類綁定、定时任务、播放器清單…）→ `data/extra/`
  - `static/player/*.js`（「视频 → 播放器」各線路程式碼）→ `data/player/`
  - `static/js/playerconfig.js`（播放器参数）、`application/route.php`（URL 地址设置）、`static/js/tj.js`（統計代碼）→ `data/files/`（q26）
  - `false`（預設）：每次部署都還原成 repo 版本，要保留的設定請改進 repo（q21）
  - `true`：存在上面的 `data/` 底下，部署不覆蓋；repo 新增的檔案會補進去，但 repo 改過的檔案（例如新增播放器改了 `vodplayer.php`、`static/player/xxx.js`）不會更新，要到後台改或手動複製
  - 第一次切成 `true`（目錄是空的、單檔不存在）時，先從目前執行中的容器抄出來，所以上次部署後在後台改的設定不會不見；VPS 上還沒有容器才用 repo 版本
  - 從 `true` 切回 `false` 時 `data/` 底下的這些不會刪，再切回 `true` 會沿用裡面的舊設定；想改從 repo 重新開始就先刪掉 `data/extra/`、`data/player/`、`data/files/`（要單獨重來就只刪那一個）
  - 資料庫的內容（例如自定义接口清單）兩種都不受影響
- 後台上傳的檔案存在 `data/upload/`，部署不會覆蓋；repo 的 `upload/` 新增的檔案會補進去，repo 刪掉的不會跟著刪（q22）。這是部署時在 VPS 產生的 `deploy/docker-compose.override.yml` 掛進去的，本機 Docker 沒有。
- 部署的是 push 上去的 commit，本機沒 commit 的修改不會上去。
- 後台入口 `hwyayl.php` 允許寫死的 4 個 IP，加上 ENV_APP 的 `PHP_ADMIN_ALLOWED_IPS`（逗號分隔）；被 403 時把自己的 IP 加進去再重新部署。經 nginx 時網站靠 nginx 帶的 `X-Real-IP` 取得真實 IP（Apache mod_remoteip，只信任 Docker 閘道），nginx 設定見 `deploy/nginx/`。
- 要重來（清空資料庫重新匯入）：在 VPS `cd ~/php/orange_house/source/deploy && docker compose down -v`，放回 SQL 檔再部署。
