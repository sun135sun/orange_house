# GitHub Actions 部署（dev）

workflow：`.github/workflows/deploy-app.yml`

流程：push 到 `dev`（或在 Actions 頁手動執行）→ 經 Tailscale 連到 VPS → SSH 上傳程式到 `/home/<SSH_USER>/php/orange_house/source/` → 把 `ENV_APP` 寫成 `source/deploy/.env` → 在 `source/deploy/` 建置映像、把 repo 的 `upload/` 補進 `data/upload/`、`docker compose up -d` → 確認 `/ohohoh/` 回 200。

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
- `WEB_PORT`：VPS 上沒被佔用的 port
- `PHP_APP_DEBUG=false`
- `DOCKER_SUBNET` / `DOCKER_GATEWAY`：和 VPS 上其他 Docker 網路衝突時才改

## 2. VPS 準備（一次性）

1. 已加入 tailnet，Tailscale ACL 允許 `tag:ci` 連 SSH port。
2. `AI_VPS` 的帳號可以執行 `docker`（在 `docker` 群組），有 `docker compose` v2 plugin。
3. Dockerfile 用了 BuildKit 語法（`COPY <<EOF`），VPS 的 Docker 要能用 BuildKit 建置（有 buildx plugin）。
4. **第一次部署前**，把資料庫備份放到 `~/php/orange_house/db/db_mysql_data.sql`（約 1.3GB，不在 git 裡）：
   ```bash
   ssh <vps> 'mkdir -p ~/php/orange_house/db'
   scp deploy/db/db_mysql_data.sql <vps>:~/php/orange_house/db/
   ```
   沒放的話第一次部署會直接失敗並提示。第一次部署會匯入這個檔，可能要一小時以上；之後資料庫存在 Docker volume `orangeh_mysql_data`，不再匯入，SQL 檔可以刪。

## 3. 注意

- VPS 目錄 `~/php/orange_house/`：`source/` 每次部署整個換掉；`db/` 放第一次匯入的 SQL；`data/upload/` 是網站的 `upload/`。
- 每次部署都會重建 web 容器：後台改的系統設定（`application/extra/*.php`）會還原成 repo 版本，要保留的設定請改進 repo（q21）。資料庫的內容不受影響。
- 後台上傳的檔案存在 `data/upload/`，部署不會覆蓋；repo 的 `upload/` 新增的檔案會補進去，repo 刪掉的不會跟著刪（q22）。這是部署時在 VPS 產生的 `deploy/docker-compose.override.yml` 掛進去的，本機 Docker 沒有。
- 部署的是 push 上去的 commit，本機沒 commit 的修改不會上去。
- 後台入口 `hwyayl.php` 的 IP 白名單寫死在檔案裡，不讀 `PHP_ADMIN_ALLOWED_IPS`；從 VPS 進後台被 403 時要改 `hwyayl.php`。
- 要重來（清空資料庫重新匯入）：在 VPS `cd ~/php/orange_house/source/deploy && docker compose down -v`，放回 SQL 檔再部署。
