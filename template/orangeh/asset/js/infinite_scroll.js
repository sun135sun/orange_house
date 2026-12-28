/*
 * 分類頁下拉載入下一頁（由 module/infinite_scroll.html 決定哪些分類載入這支）
 *
 * 觸發時機：列表底部的狀態列距離畫面不到 600px 時
 * 1. 成功：抓「下一页」的整頁 HTML，取出影片接到列表後面，沒有下一頁就顯示「已经到底了」
 * 2. 失敗（斷線、逾時、回傳的頁面沒有影片）：停止自動載入，改成點擊重試，避免一直重打伺服器
 * 3. 跳過：瀏覽器不支援、列表是空的 → 什麼都不做，保留原本的分頁按鈕
 * 副作用：隱藏原本的分頁按鈕；離開頁面時把已載入的列表存進 sessionStorage，按返回時還原
 */
(function ($) {
    var $list = $('.stui-vodlist').first();
    var $paging = $('.stui-pannel__ft').first();

    if (!$list.length || !$paging.length || !window.IntersectionObserver || !window.DOMParser) return;

    var STORE_KEY = 'oh_infinite:' + location.pathname + location.search;
    var STORE_TTL = 30 * 60 * 1000; // 30 分鐘：太久沒回來就重新看最新的第 1 頁

    var seen = {};
    var listHtml = '';
    var nextUrl = '';
    var loading = false;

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

    function setStatus(state) {
        if (state === 'error') {
            $status.html('<button type="button" class="oh-infinite__retry">加载失败，点击重试</button>');
        } else {
            $status.text(state === 'end' ? '已经到底了' : '加载中...');
        }
    }

    var observer = new IntersectionObserver(function (entries) {
        if (entries[entries.length - 1].isIntersecting) load();
    }, { rootMargin: '0px 0px 600px 0px' }); // 提早 600px（約手機一個畫面）載入，滑到底時通常已經接好

    // observer 只在「進入 / 離開」範圍時通知；接上新影片後狀態列可能還在範圍內，重新觀察才會再觸發
    function watch() {
        observer.unobserve($status[0]);
        if (nextUrl) {
            setStatus('loading');
            observer.observe($status[0]);
        } else {
            setStatus('end');
        }
    }

    function fail() {
        loading = false;
        observer.unobserve($status[0]);
        setStatus('error');
    }

    function load() {
        if (loading || !nextUrl) return;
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

    $status.on('click', '.oh-infinite__retry', load);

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
                next: nextUrl
            }));
        } catch (e) {}
    });

    if (isBackNavigation()) restore();
    watch();
})(jQuery);
