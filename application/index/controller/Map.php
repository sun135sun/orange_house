<?php
namespace app\index\controller;
use think\Controller;

class Map extends Base
{
    // 一批 12 部：手機一行 3 個 × 4 行，剛好排滿一個畫面
    const BATCH_NUM = 12;
    // 最多 20 批 = 240 部：越後面的批次要跳過越多筆，MySQL 可能改成整張表排序，一定要有上限
    const BATCH_MAX = 20;

    public function __construct()
    {
        parent::__construct();
    }

    /**
     * 首頁最新影片分批載入：網址 ?page=N 對應第 N 批，前端由 infinite_scroll.js 接著抓
     * 不用標籤的 paging="yes"：它每一批都會多算一次總筆數，這裡只需要知道還有沒有下一批
     */
    public function index()
    {
        $param = mac_param_url();
        $page = min($param['page'], self::BATCH_MAX);
        $this->assign('batch', [
            'num'   => self::BATCH_NUM,
            // 標籤的 start 從 1 起算，但傳 1 會被當成跳過 1 筆（Vod::listCacheData 只在大於 1 時減 1），第一批要傳 0
            'start' => $page == 1 ? 0 : ($page - 1) * self::BATCH_NUM + 1,
            'next'  => $page < self::BATCH_MAX ? $page + 1 : 0,
        ]);
        return $this->label_fetch('map/index');
    }

}
