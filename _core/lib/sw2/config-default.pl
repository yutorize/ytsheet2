################# デフォルト設定 #################
use strict;
use utf8;

package set;

require $::core_dir . '/lib/config-default.pl';

our $game = 'sw2';
our $system_id = 'sw2.5';

# config.cgiのほうが優先されます
# 変更する場合は同様の項目をconfig.cgiに追記してください
# （CGIアップデート時に上書きされるため）
  
## ●タイトル
  our $title = 'ゆとシートⅡ for SW2.5';


## ●グループ設定
 # ["ID", "ソート順(空欄で非表示)", "分類名", "分類の説明文"],
 # 選択時はここで書いた順番、キャラ一覧(グループ別)ではソート順で数字が小さい方から表示されます
 # 増減OK
  our @groups = (
    ["pc",  "01", "ＰＣ", "プレイヤーキャラクター"],
    ["npc", "99", "ＮＰＣ", "ノンプレイヤーキャラクター"],
  );

 # デフォルトのグループID
  our $group_default = 'pc';

 # グループ自動移動（レベルと経験点で自動で分ける設定）
 # ['自動にしたいグループのID', 上限Lv, 上限経験点],
  our @grades = ( 
   #['s-',  3,   4999],
   #['s0',  4,  10000],
   #['s1',  6,  19000],
   #['s2',  8,  33000],
   #['s3', 10,  55000],
   #['s4', 12,  88000],
   #['s5', 14, 133000],
   #['s6', 15, 160000],
  );


## ●キャラクターシートの各種初期値
  our $make_exp   = 3000;
  our $make_money = 1200;
  our $make_honor = 0;
  our $make_fix   = 0;


## ●2.5未実装要素の表示設定 (ON=1)
 # 全ての技能を表示
  our $all_class_on = 1;


## ●冒険者ランク
  our @adventurer_rank = (
    ['ダガー',            20,  0],
    ['レイピア',          50,  5],
    ['ブロードソード',   100, 10],
    ['グレートソード',   200, 20],
    ['フランベルジュ',   300, 30],
    ['センチネル',       500, 50],
    ['ハイペリオン',     700, 70],
    ['〈始まりの剣〉'  ,1000,100],
    ['〈始まりの剣〉★',1500,150],
  );
  our @adventurer_rank_name;
  push (@adventurer_rank_name, @$_[0]) foreach (@adventurer_rank);
## ●バルバロス栄光ランク
  our @barbaros_rank = (
    ['岩石',            20,  0],
    ['黒鉛',            50,  5],
    ['青銅',           100, 10],
    ['鋼鉄',           200, 20],
    ['白銀',           300, 30],
    ['黄金',           500, 50],
    ['白金',           700, 70],
    ['〈イグニス〉'  ,1000,100],
    ['〈イグニス〉★',1500,150],
  );
  our @barbaros_rank_name;
  push (@barbaros_rank_name, @$_[0]) foreach (@barbaros_rank);
## ●不名誉称号
  our @notoriety_rank = (
    ['ゴブリン級迷惑',       1],
    ['ボルグ級危険',        21],
    ['オーガ級外道',        51],
    ['トロール級極悪',     101],
    ['ドレイク級人族の敵', 201],
    ['蛮王級世界破壊者',   501],
  );
  our @notoriety_barbaros_rank = (
    ['小心者',         1],
    ['ビビリ',        21],
    ['腰抜け',        51],
    ['敗者',         101],
    ['臆病者',       201],
    ['コボルド以下', 501],
  );

## ●戦闘特技
 # 習得レベル
  our @feats_lv = (1,3,5,7,9,11,13,15,16,17);

## ●メイキング
  our $making_max = 0; # 作成板の最大保存数（0で無制限）
  # making_maxが0のとき、keep+unit件に達したら古いunit件を過去ログへ退避する。
  # 両方0で自動退避なし。過去ログも一覧・検索の対象になる。
  our $making_archive_keep = 10000;
  our $making_archive_unit = 10000;
  our $average_over = 0;
  our $adventurer_onlyonce = 0;
  our $making_interval = 0;
  

## ●アビスカース表
our %curseList = (
  '1-1' => '自傷の',                    '3-1' => 'たどたどしい'  , '4-1' => '鈍重な'    , '5-1' => '醜悪な'  , '6-1' => '正直者の',
  '1-2' => '嘆きの', '2-2' => '難しい', '3-2' => '代弁する'      , '4-2' => '定まらない', '5-2' => '唸る'    , '6-2' => '乗り物酔いの',
  '1-3' => '優しき', '2-3' => '軟弱な', '3-3' => '施しは受けない', '4-3' => '錯乱の'    , '5-3' => 'ふやけた', '6-3' => '碧を厭う',
  '1-4' => '差別の', '2-4' => '病弱な', '3-4' => '死に近い'      , '4-4' => '足絡みの'  , '5-4' => '古傷の'  , '6-4' => '我慢できない',
  '1-5' => '脆弱な', '2-5' => '過敏な', '3-5' => 'おしゃれな'    , '4-5' => '滑り落ちる', '5-5' => 'まばゆい',
  '1-6' => '無謀な', '2-6' => '陽気な', '3-6' => 'マナを吸う'    , '4-6' => '悪臭放つ'  , '5-6' => '栄光なき', '6-6' => 'のろまな',
  # '2-1' => '重い', '6-5' => 'つきまとう',
);

## ●穢れ表、アビス侵蝕表など
our @effects = (
  { name => '穢れ',
    pointName => '穢れ度',
    calc => [1],
    type => ['text','number'],
    header => ['理由や影響','穢れの増加'],
  },
  { name => 'アビス侵蝕',
    pointName => 'アビス汚染度',
    calc => [1],
    type => ['text','number'],
    header => ['影響','汚染度の増加'],
  },
  { name => '魔動義体',
    pointName => '負荷ポイント合計',
    rankName => '負荷段階',
    calc => [1],
    header => ['種類','負荷ポイント'],
    type => ['text','number'],
    rank => [
      [0.5, 1],
      [5.0, 2],
      [8.0, 3],
      [10 , 4],
    ],
    valueAttr => ['','step="0.5"'],
  },
  { name => '魔神化',
    notes => 'ヴァイスシティ',
    pointName => '魔神化影響点',
    calc => [1],
    type => ['text','number'],
    header => ['魔神化能力','影響点'],
  },
  { name => '疲労度',
    notes => 'デモンズライン',
    type => ['text','checkbox'],
    fix => ['1:影響なし','2:行為判定-1','3:行為判定さらに-1','4:一時的に気絶','5以上:死亡'],
  },
  { name => '契約印／染蝕度',
    notes => 'モノクロマティカ',
    pointName => '契約深度',
    calc => [2],
    header => ['名称','消費','獲得数'],
    type => ['text','number','number'],
    fix => ['▼晨影印','▲飛輪印','●薄明印','◆黎旦印','染蝕度'],
  },
  { name => '自由記入：１列',
    calc => [1],
    type => ['text'],
  },
  { name => '自由記入：２列',
    calc => [1],
    type => ['text','text'],
  },
  { name => '自由記入：３列',
    calc => [2],
    type => ['text','text','text'],
  },
);


## ●特殊ハウスルール向け
 # 戦闘用アイテム欄
 # our $battleitem = 1;

 # 成長タイプ O=1000毎 ／ A=1000＋(10*成長回数)
 # our $growtype = '';


## ●各種ファイルへのパス
  our $data_dir = './data/'; # データ格納ディレクトリ
  our $passfile = $data_dir . 'charpass.cgi'; # パスワード記録ファイル
  our $listfile = $data_dir . 'charlist.cgi'; # キャラクター一覧ファイル
  our $makelist = $data_dir . 'makelist.cgi'; # 能力値作成データファイル
  our $making_archive_dir = $data_dir . 'makelist-log/'; # 能力値作成の過去ログ保存先
  our $char_dir = $data_dir . 'chara/'; # キャラクターデータ格納ディレクトリ

  our $lib_edit_char   = $::core_dir . '/lib/sw2/edit-chara.pl';  # 編集画面
  our $lib_calc_char   = $::core_dir . '/lib/sw2/calc-chara.pl';  # 保存処理
  our $lib_view_char   = $::core_dir . '/lib/sw2/view-chara.pl';  # シート表示
  our $lib_palette_sub = $::core_dir . '/lib/sw2/palette-sub.pl'; # チャットパレット
  our $lib_list_char   = $::core_dir . '/lib/sw2/list-chara.pl';  # 一覧
  our $lib_making      = $::core_dir . '/lib/sw2/making.pl';      # 能力値作成
  our $lib_list_make   = $::core_dir . '/lib/sw2/list-making.pl'; # 能力値作成の一覧
  our $lib_js_consts   = $::core_dir . '/lib/sw2/js-consts.pl';   # JS固定値
  our $lib_json_sub    = $::core_dir . '/lib/sw2/json-sub.pl';    # JSON出力
  our $lib_convert     = $::core_dir . '/lib/sw2/convert.pl';     # コンバート

  # 各種データ
  our $data_races = $::core_dir . '/lib/sw2/data-races.pl';  # 種族
  our $data_items = $::core_dir . '/lib/sw2/data-items.pl';  # アイテムカテゴリ
  our $data_faith = $::core_dir . '/lib/sw2/data-faith.pl';  # 信仰
  our $data_feats = $::core_dir . '/lib/sw2/data-feats.pl';  # 戦闘特技
  our $data_class = $::core_dir . '/lib/sw2/data-class.pl';  # 技能、練技・呪歌など
  our $data_mons  = $::core_dir . '/lib/sw2/data-mons.pl';   # 魔物分類

  # HTMLテンプレート
  our $icon_dir   = $::core_dir . '/skin/sw2/img/'; # 武器アイコンのあるディレクトリ
  our $skin_tmpl  = $::core_dir . '/skin/sw2/index.html';         # 一覧／登録フォーム等の大枠
  our $skin_sheet = $::core_dir . '/skin/sw2/sheet-chara.html';   # キャラクターシート
  
  # 魔物・アイテム・魔法/流派などの設定
  our %lib_type = (
    'm' => {
      listFile => $data_dir . 'monslist.cgi',
      dataDir => $data_dir . 'mons/',
      edit => $::core_dir . '/lib/sw2/edit-mons.pl',
      calc => $::core_dir . '/lib/sw2/calc-mons.pl',
      view => $::core_dir . '/lib/sw2/view-mons.pl',
      list => $::core_dir . '/lib/sw2/list-mons.pl',
      skin => $::core_dir . '/skin/sw2/sheet-monster.html',
      sheetType => 'mons',
    },
    'i' => {
      listFile => $data_dir . 'itemlist.cgi',
      dataDir => $data_dir . 'item/',
      edit => $::core_dir . '/lib/sw2/edit-item.pl',
      calc => $::core_dir . '/lib/sw2/calc-item.pl',
      view => $::core_dir . '/lib/sw2/view-item.pl',
      list => $::core_dir . '/lib/sw2/list-item.pl',
      skin => $::core_dir . '/skin/sw2/sheet-item.html',
      sheetType => 'item',
    },
    'a' => {
      listFile => $data_dir . 'artslist.cgi',
      dataDir => $data_dir . 'arts/',
      edit => $::core_dir . '/lib/sw2/edit-arts.pl',
      calc => $::core_dir . '/lib/sw2/calc-arts.pl',
      view => $::core_dir . '/lib/sw2/view-arts.pl',
      list => $::core_dir . '/lib/sw2/list-arts.pl',
      skin => $::core_dir . '/skin/sw2/sheet-arts.html',
      sheetType => 'arts',
    },
  );

# シート初期値の変更
our %customizedInitialValues = (
    # キャラクターデータ
    '' => {
        # 例：「キャラクター名」の初期値を「unnamed」にする
        # 'characterName' => 'unnamed',
    },

    # 魔物データ
    m => {
        # 例：「発言者色」の初期値を「#CCCCCC」にする
        # 'nameColor' => '#CCCCCC',
    },

    # アイテムデータ
    i => {
        # 例：「価格」のデフォルト値を「取引不可」にする
        # 'price' => '取引不可',
    },

    # 魔法・神格・流派データ
    a => {
        # 例：「カテゴリ」のデフォルト値を「魔法／練技・呪歌など」にする
        # 'category' => 'magic',
    },
);

# 魔法・神格・流派の項目の最大文字数
our %fieldMaxLengths;
$fieldMaxLengths{a} = {
  magicClass => { max => 26, category => 'magic' },
  magicLevel => { max =>  6, category => 'magic', recordKey => 'magic' },
  godClass   => { max =>  4, category => 'god' },
  godRank    => { max =>  3, category => 'god' },
  godArea    => { max => 30, category => 'god' },
  schoolArea => { max => 30, category => 'school' },
};

1;