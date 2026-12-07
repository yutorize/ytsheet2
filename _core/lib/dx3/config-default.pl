################# デフォルト設定 #################
use strict;
use utf8;

package set;

require $::core_dir . '/lib/config-default.pl';

our $game = 'dx3';

# config.cgiのほうが優先されます
# 変更する場合は同様の項目をconfig.cgiに追記してください
# （CGIアップデート時に上書きされるため）
  
## ●タイトル
  our $title = 'ゆとシートⅡ for DX3rd';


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


## ●キャラクターシートの各種初期値
  our $make_exp = 130;
  our $make_fix   = 0;


## ●カンパニー規模
  our %companySize = (
    'パーソナル' => {slot => 1, exp =>  0},
    'ごく小規模' => {slot => 2, exp =>  2},
    '小規模'     => {slot => 3, exp =>  4},
    '中規模'     => {slot => 4, exp =>  6},
    '大規模'     => {slot => 5, exp => 10},
    '超大規模'   => {slot => 6, exp => 15},
  );

## ●各種ファイルへのパス
  our $data_dir = './data/'; # データ格納ディレクトリ
  our $passfile = $data_dir . 'charpass.cgi'; # パスワード記録ファイル
  our $listfile = $data_dir . 'charlist.cgi'; # キャラクター一覧ファイル
  our $char_dir = $data_dir . 'chara/'; # キャラクターデータ格納ディレクトリ

  our $lib_edit_char   = $::core_dir . '/lib/dx3/edit-chara.pl';  # 編集画面
  our $lib_calc_char   = $::core_dir . '/lib/dx3/calc-chara.pl';  # 保存処理
  our $lib_view_char   = $::core_dir . '/lib/dx3/view-chara.pl';  # シート表示
  our $lib_palette_sub = $::core_dir . '/lib/dx3/palette-sub.pl'; # チャットパレット
  our $lib_list_char   = $::core_dir . '/lib/dx3/list-chara.pl';  # 一覧
  our $lib_json_sub    = $::core_dir . '/lib/dx3/json-sub.pl';    # JSON出力
  our $lib_convert     = $::core_dir . '/lib/dx3/convert.pl';     # コンバート

  # 各種データ
  our $data_syndrome = $::core_dir . '/lib/dx3/data-syndrome.pl';  # シンドロームのデータ

  # HTMLテンプレート
  our $skin_tmpl  = $::core_dir . '/skin/dx3/index.html';      # 一覧／登録フォーム等の大枠
  our $skin_sheet = $::core_dir . '/skin/dx3/sheet-chara.html';   # キャラクターシート

  # エネミー・ユニット・その他データの設定
  our %lib_type = (
    'e' => {
      listFile => $data_dir . 'enemylist.cgi',
      dataDir => $data_dir . 'enemy/',
      edit => $::core_dir . '/lib/dx3/edit-enemy.pl',
      calc => $::core_dir . '/lib/dx3/calc-enemy.pl',
      view => $::core_dir . '/lib/dx3/view-enemy.pl',
      list => $::core_dir . '/lib/dx3/list-enemy.pl',
      skin => $::core_dir . '/skin/dx3/sheet-enemy.html',
      sheetType => 'enemy',
    },
    'u' => {
      listFile => $data_dir . 'unitlist.cgi',
      dataDir => $data_dir . 'unit/',
      edit => $::core_dir . '/lib/dx3/edit-unit.pl',
      calc => $::core_dir . '/lib/dx3/calc-unit.pl',
      view => $::core_dir . '/lib/dx3/view-unit.pl',
      list => $::core_dir . '/lib/dx3/list-unit.pl',
      skin => $::core_dir . '/skin/dx3/sheet-unit.html',
      sheetType => 'unit',
    },
    'd' => {
      listFile => $data_dir . 'otherlist.cgi',
      dataDir => $data_dir . 'other/',
      edit => $::core_dir . '/lib/dx3/edit-other.pl',
      calc => $::core_dir . '/lib/dx3/calc-other.pl',
      view => $::core_dir . '/lib/dx3/view-other.pl',
      list => $::core_dir . '/lib/dx3/list-other.pl',
      skin => $::core_dir . '/skin/dx3/sheet-other.html',
      sheetType => 'other',
      selectRecord => sub {
        require $::core_dir . '/lib/dx3/data-other.pl';
        my ($data, $linkId) = @_;
        my %pc = data::dx3_other::upgradeKeys($data);
        return data::dx3_other::recordList()->select(\%pc, $linkId);
      },
    },
  );

## ●シート初期値の変更
  our %customizedInitialValues = (
    '' => {
        # 例：「侵蝕率効果表」の「エフェクトアーカイブ適用」を初期状態で有効にする
        # 'encroachEaOn' => '1',
    },
    u => {
        # 'unitName' => 'unnamed',
    },
  );

1;
