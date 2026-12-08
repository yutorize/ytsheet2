################# デフォルト設定 #################
use strict;
use utf8;

package set;

require $::core_dir . '/lib/config-default.pl';

our $game = 'ar2e';

# config.cgiのほうが優先されます
# 変更する場合は同様の項目をconfig.cgiに追記してください
# （CGIアップデート時に上書きされるため）
  
## ●タイトル
  our $title = 'ゆとシートⅡ for AR2E';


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
  our $make_exp   = 0;
  our $make_money = 500;
  our $make_fix   = 0;

## ●各種選択肢
  our @enemyTaxa = qw/植物 動物 人間 妖精 妖魔 アンデッド 精霊 人造生物 機械 魔獣 霊獣 巨人 竜 魔族/;


## ●各種ファイルへのパス
  our $data_dir = './data/'; # データ格納ディレクトリ
  our $passfile = $data_dir . 'charpass.cgi'; # パスワード記録ファイル
  our $listfile = $data_dir . 'charlist.cgi'; # キャラクター一覧ファイル
  our $char_dir = $data_dir . 'chara/'; # キャラクターデータ格納ディレクトリ

  our $lib_edit_char   = $::core_dir . '/lib/ar2e/edit-chara.pl';  # 編集画面
  our $lib_calc_char   = $::core_dir . '/lib/ar2e/calc-chara.pl';  # 保存処理
  our $lib_view_char   = $::core_dir . '/lib/ar2e/view-chara.pl';  # シート表示
  our $lib_palette_sub = $::core_dir . '/lib/ar2e/palette-sub.pl'; # チャットパレット
  our $lib_list_char   = $::core_dir . '/lib/ar2e/list-chara.pl';  # 一覧
  our $lib_json_sub    = $::core_dir . '/lib/ar2e/json-sub.pl';    # JSON出力
  our $lib_convert     = $::core_dir . '/lib/ar2e/convert.pl';     # コンバート

  # 各種データ
  our $data_races = $::core_dir . '/lib/ar2e/data-races.pl';  # 種族
  our $data_class = $::core_dir . '/lib/ar2e/data-class.pl';  # クラス

  # HTMLテンプレート
  our $icon_dir   = $::core_dir . '/skin/ar2e/img/'; # 武器アイコンのあるディレクトリ
  our $skin_tmpl  = $::core_dir . '/skin/ar2e/index.html';         # 一覧／登録フォーム等の大枠
  our $skin_sheet = $::core_dir . '/skin/ar2e/sheet-chara.html';   # キャラクターシート

  # エネミー・ギルド・その他データの設定
  our %lib_type = (
    'e' => {
      listFile => $data_dir . 'enemylist.cgi',
      dataDir => $data_dir . 'enemy/',
      edit => $::core_dir . '/lib/ar2e/edit-enemy.pl',
      calc => $::core_dir . '/lib/ar2e/calc-enemy.pl',
      view => $::core_dir . '/lib/ar2e/view-enemy.pl',
      list => $::core_dir . '/lib/ar2e/list-enemy.pl',
      skin => $::core_dir . '/skin/ar2e/sheet-enemy.html',
      sheetType => 'enemy',
    },
    'g' => {
      listFile => $data_dir . 'guildlist.cgi',
      dataDir => $data_dir . 'guild/',
      edit => $::core_dir . '/lib/ar2e/edit-guild.pl',
      calc => $::core_dir . '/lib/ar2e/calc-guild.pl',
      view => $::core_dir . '/lib/ar2e/view-guild.pl',
      list => $::core_dir . '/lib/ar2e/list-guild.pl',
      skin => $::core_dir . '/skin/ar2e/sheet-guild.html',
      sheetType => 'guild',
    },
    'd' => {
      listFile => $data_dir . 'otherlist.cgi',
      dataDir => $data_dir . 'other/',
      edit => $::core_dir . '/lib/ar2e/edit-other.pl',
      calc => $::core_dir . '/lib/ar2e/calc-other.pl',
      view => $::core_dir . '/lib/ar2e/view-other.pl',
      list => $::core_dir . '/lib/ar2e/list-other.pl',
      skin => $::core_dir . '/skin/_common/sheet-other.html',
      sheetType => 'other',
      selectRecord => sub {
        require $::core_dir . '/lib/ar2e/data-other.pl';
        return data::ar2e_other::recordList()->select(@_);
      },
    },
  );

# シート初期値の変更
our %customizedInitialValues = (
    '' => {
        # 例：「キャラクター名」の初期値を「unnamed」にする
        # 'characterName' => 'unnamed',
    },
);

1;