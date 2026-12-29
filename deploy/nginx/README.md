# VPS 的 nginx 反向代理（orangeh.top）

DNS：`*.orangeh.top` → A `208.98.53.36`；容器對外 port：`WEB_PORT=9980`（ENV_APP）。

## 安裝

```bash
sudo apt install -y nginx
sudo cp orangeh.top.conf /etc/nginx/conf.d/orangeh.top.conf
sudo nginx -t && sudo systemctl reload nginx
bash test-nginx.sh                       # 預設測 mnimninminmi.orangeh.top
```

部署後這兩個檔在 `~/php/orange_house/source/deploy/nginx/`。`source/` 每次部署都會被換掉，所以 nginx 用的設定要複製到 `/etc/nginx/`，不要用連結。

## Cloudflare 代理（DNS 橘色雲）

`orangeh.top.conf` 已經處理：只有從 Cloudflare 的 IP 連進來時，才用 `CF-Connecting-IP` 當真實 IP，並採用 Cloudflare 傳來的 https 或 http。後台 IP 白名單看到的是使用者的真實 IP。

Cloudflare 的 SSL/TLS 模式要和 VPS 配合，不然會無限轉址或 502：

| Cloudflare SSL 模式 | VPS 要做的 |
|---|---|
| Flexible | 不用 certbot，nginx 只開 80。**不要**再跑 `certbot --nginx`，它加的 http 轉 https 會讓網頁無限轉址 |
| Full (strict)（建議） | 照下面「HTTPS」用 certbot 申請憑證，Cloudflare 到 VPS 也是加密的 |

Cloudflare 的 IP 範圍很少改；要更新時看 https://www.cloudflare.com/ips-v4 和 ips-v6，改 `set_real_ip_from` 那幾行。

## 後台網域 orangeh.aiaaaiii.xyz

`mnimninminmi.orangeh.top` 經 gcdn CDN，nginx 拿不到真實 IP，後台白名單會一律 403，所以後台另用這個網域（DNS 開 Cloudflare 代理，不經 gcdn）。

```bash
sudo cp orangeh.aiaaaiii.xyz.conf /etc/nginx/conf.d/
sudo nginx -t && sudo systemctl reload nginx
sh test-nginx.sh orangeh.aiaaaiii.xyz     # 第 4 項會顯示 Cloudflare 代理
```

- 打 `https://orangeh.aiaaaiii.xyz/` 會轉到 `/hwyayl.php`；其他路徑照常轉給網站。
- 白名單看到的是 Cloudflare 帶的真實 IP，你的 IP 要在 `hwyayl.php` 寫死的清單或 ENV_APP 的 `PHP_ADMIN_ALLOWED_IPS` 裡。
- aiaaaiii.xyz 在 Cloudflare 是獨立的網域，SSL 模式要另外設，規則同上面「Cloudflare 代理」的表格。要用 Full (strict) 就 `sudo certbot --nginx -d orangeh.aiaaaiii.xyz`。
- 這個網域不能 CNAME 到 gcdn 或其他 CDN，不然又會拿不到真實 IP。

## HTTPS

```bash
sudo apt install -y certbot python3-certbot-nginx
sudo certbot --nginx -d mnimninminmi.orangeh.top     # 有其他子網域就多加 -d
bash test-nginx.sh                             # 第 6 項應該變成 OK
```

- certbot 會直接改 `/etc/nginx/conf.d/orangeh.top.conf`，加上 443 和 http 轉 https，也會自動續約。
- `*.orangeh.top` 萬用憑證只能用 DNS 驗證（要 DNS 商的 API），這裡沒有用。

## 注意

- 防火牆要開 80、443（`sudo ufw allow 'Nginx Full'`）。
- 改完 nginx 設定都要 `sudo nginx -t && sudo systemctl reload nginx`。
