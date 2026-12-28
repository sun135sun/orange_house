/*
 * 首頁、分類頁下拉載入下一頁（由 module/infinite_scroll.html 載入，用在 map/index、vod/type、vod/show）
 *
 * 觸發時機：列表底部的狀態列距離畫面不到 200px，並停留 2 秒
 * 1. 成功：抓「下一页」的整頁 HTML，取出影片接到列表後面，沒有下一頁就顯示「已经到底了」
 * 2. 暫停：連續自動載入 5 頁後停下來，等使用者按「点击载入更多影片」才繼續
 * 3. 失敗（斷線、逾時、回傳的頁面沒有影片）：停止自動載入，改成點擊重試，避免一直重打伺服器
 * 4. 跳過：2 秒內滑走就不載入；瀏覽器不支援、列表是空的 → 什麼都不做，保留原本的分頁按鈕
 * 按鈕一直放在列表底部（樣式、文字、延遲比照熱門頁 hot/index.html），不想等的人可以直接按
 * 副作用：隱藏原本的分頁按鈕；離開頁面時把已載入的列表存進 sessionStorage，按返回時還原
 */
(function ($) {
    var $list = $('.stui-vodlist').first();
    var $paging = $('.stui-pannel__ft').first();

    if (!$list.length || !$paging.length || !window.IntersectionObserver || !window.DOMParser) return;

    var STORE_KEY = 'oh_infinite:' + location.pathname + location.search;
    var STORE_TTL = 30 * 60 * 1000; // 30 分鐘：太久沒回來就重新看最新的第 1 頁

    // 每載入一頁，資料庫就要重算總筆數再抓一次列表，頁數越後面越慢；用停頓和暫停限制一直往下滑的查詢量
    var LOAD_DELAY = 2000; // 停留 2 秒才載入，和熱門頁一致；快速滑過不算
    var PAUSE_EVERY = 5;   // 5 頁 = 60 部，手機約 5 個畫面

    var seen = {};
    var listHtml = '';
    var nextUrl = '';
    var loading = false;
    var delayTimer = null;
    var autoCount = 0; // 上次按按鈕（或進頁面）之後，已經載入的頁數

    function getItems(doc) {
        return $(doc).find('.stui-vodlist').first().children('li').get();
    }

    function getNextUrl(doc) {
        return $(doc).find('.oh-page-next').attr('href') || '';
    }

    // 瀏覽途中有新影片採集進來時，後面的影片會往下一頁擠，下一頁會出現已經顯示過的影片，要濾掉
    function takeNewItems(items) {
        return $.grep(items, function (li) {
            var href = $(li).find('.stui-vodlist__thumb').attr('href');
            if (!href || seen[href]) return false;
            seen[href] = true;
            return true;
        });
    }

    function toHtml(items) {
        return $.map(items, function (li) { return li.outerHTML; }).join('');
    }

    var firstItems = getItems(document);
    if (!firstItems.length) return;

    // 要在 lazyload 執行前取 HTML，否則會存到已經寫入背景圖的版本
    listHtml = toHtml(takeNewItems(firstItems));
    nextUrl = getNextUrl(document);

    var $status = $('<div class="oh-infinite" role="status"></div>');
    $paging.hide().after($status);

    var BTN_TEXT = {
        wait: '载入更多影片......',
        loading: '载入中......',
        pause: '点击载入更多影片',
        error: '加载失败，点击重试'
    };

    function setStatus(state) {
        if (state === 'end') {
            $status.text('已经到底了');
            return;
        }
        if (!$status.children('.load-more-btn').length) {
            $status.html('<button type="button" class="load-more-btn"></button>');
        }
        $status.children('.load-more-btn').text(BTN_TEXT[state]).prop('disabled', state === 'loading');
    }

    var observer = new IntersectionObserver(function (entries) {
        clearTimeout(delayTimer);
        if (entries[entries.length - 1].isIntersecting) delayTimer = setTimeout(load, LOAD_DELAY);
    }, { rootMargin: '0px 0px 200px 0px' }); // 只提早 200px：再大的話，電腦大螢幕一打開還沒滑就會先抓第 2 頁

    function stopWatch() {
        clearTimeout(delayTimer);
        observer.unobserve($status[0]);
    }

    // observer 只在「進入 / 離開」範圍時通知；接上新影片後狀態列可能還在範圍內，重新觀察才會再觸發
    function watch() {
        stopWatch();
        if (!nextUrl) {
            setStatus('end');
        } else if (autoCount >= PAUSE_EVERY) {
            setStatus('pause');
        } else {
            setStatus('wait');
            observer.observe($status[0]);
        }
    }

    function fail() {
        loading = false;
        stopWatch();
        setStatus('error');
    }

    function load() {
        if (loading || !nextUrl) return;
        stopWatch(); // 等待中直接按按鈕時，取消倒數，避免同一頁載入完又馬上多抓一頁
        loading = true;
        setStatus('loading');

        // 不用 $.ajax：它會帶 X-Requested-With，ThinkPHP 會當成 ajax 請求，把整頁包成 JSON 回傳
        var xhr = new XMLHttpRequest();
        xhr.open('GET', nextUrl);
        xhr.timeout = 15000; // 手機網路慢時留 15 秒，再久就讓使用者自己重試
        xhr.onerror = xhr.ontimeout = xhr.onabort = fail;
        xhr.onload = function () {
            if (xhr.status !== 200) return fail();

            var doc = new DOMParser().parseFromString(xhr.responseText, 'text/html');
            var items = getItems(doc);
            if (!items.length) return fail();

            var html = toHtml(takeNewItems(items));
            var $new = $(html).appendTo($list);
            listHtml += html;
            nextUrl = getNextUrl(doc);
            loading = false;
            autoCount++;

            // 參數和 stui_default.js 的 stui.images.lazyload 相同；只綁新的，避免舊影片重複綁定
            $new.find('.lazyload').lazyload({
                effect: 'fadeIn',
                threshold: 200,
                failurelimit: 15,
                skip_invisible: false
            });
            watch();
        };
        xhr.send();
    }

    $status.on('click', '.load-more-btn', function () {
        autoCount = 0;
        load();
    });

    /* ---------- 按返回時還原列表 ---------- */
    // PHP session 會送 Cache-Control: no-store，瀏覽器返回時多半會重新載入，
    // 不自己還原的話，看完影片按返回會回到第 1 頁最上面

    function isBackNavigation() {
        var entries = window.performance && performance.getEntriesByType ? performance.getEntriesByType('navigation') : [];
        if (entries.length) return entries[0].type === 'back_forward';
        return !!(window.performance && performance.navigation) && performance.navigation.type === 2; // 2 = 上一頁 / 下一頁
    }

    function restore() {
        var saved = null;
        try {
            saved = JSON.parse(sessionStorage.getItem(STORE_KEY));
        } catch (e) {}
        if (!saved || !saved.html || Date.now() - saved.time > STORE_TTL) return;

        // 整份列表換掉（含第 1 頁），離開期間有新影片時才不會重複或漏掉
        seen = {};
        listHtml = saved.html;
        nextUrl = saved.next;
        autoCount = saved.autoCount || 0; // 一起還原，否則按返回就能跳過暫停
        $list.html(listHtml);
        takeNewItems($list.children('li').get());

        // 這支在 DOM ready 前執行，還原的影片由 stui_default.js 統一綁 lazyload，這裡不用再綁
        if ('scrollRestoration' in history) history.scrollRestoration = 'manual';
        window.scrollTo(0, saved.top);
    }

    window.addEventListener('pagehide', function () {
        // 無痕模式或容量滿時會丟錯，存不了就算了，只是返回時回到第 1 頁
        try {
            sessionStorage.setItem(STORE_KEY, JSON.stringify({
                time: Date.now(),
                top: window.pageYOffset,
                html: listHtml,
                next: nextUrl,
                autoCount: autoCount
            }));
        } catch (e) {}
    });

    if (isBackNavigation()) restore();
    watch();
})(jQuery);
