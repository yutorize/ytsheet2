################## 編集画面の入力候補 ##################
use strict;
use utf8;

package data::ar2e_datalist;

# キャラクターとその他データの編集画面で候補を共用する。
my %options = (
  'list-timing' => <<~'HTML',
    <option value="パッシブ">
    <option value="ムーブ">
    <option value="マイナー">
    <option value="メジャー">
    <option value="リアクション">
    <option value="フリー">
    <option value="レガシー">
    <option value="セットアップ">
    <option value="イニシアチブ">
    <option value="クリンナップ">
    <option value="判定の直前">
    <option value="判定の直後">
    <option value="DRの直前">
    <option value="DRの直後">
    <option value="《》">
    <option value="戦闘不能">
    <option value="アイテム">
    <option value="戦闘前">
    <option value="効果参照">
    <option value="メイキング">
    <option value="パッシブ／メイキング">
    <option value="効果参照／メイキング">
    <option value="ムーブ／メイキング">
    <option value="セットアップ／メイキング">
    <option value="イニシアチブ／メイキング">
    <option value="判定の直後／メイキング">
    HTML
  'list-roll' => <<~'HTML',
    <option value="―">
    <option value="自動成功">
    <option value="命中判定">
    <option value="魔術判定">
    <option value="錬金術判定">
    <option value="呪歌判定">
    <option value="回避判定">
    <option value="筋力">
    <option value="器用">
    <option value="敏捷">
    <option value="知力">
    <option value="感知">
    <option value="精神">
    <option value="幸運">
    <option value="効果参照">
    HTML
  'list-target' => <<~'HTML',
    <option value="―">
    <option value="自身">
    <option value="単体">
    <option value="SL体">
    <option value="[SL+1]体">
    <option value="範囲">
    <option value="範囲（選択）">
    <option value="範囲（[SL×2]体）">
    <option value="場面">
    <option value="場面（選択）">
    <!-- <option value="十字"> -->
    <option value="十字（選択）">
    <!-- <option value="直線"> -->
    <option value="直線（選択）">
    <option value="効果参照">
    HTML
  'list-cost' => <<~'HTML',
    <option value="―">
    HTML
  'list-range' => <<~'HTML',
    <option value="―">
    <option value="10m">
    <option value="20m">
    <option value="30m">
    <option value="至近">
    <option value="武器">
    <option value="視界">
    <option value="シーン">
    <option value="効果参照">
    HTML
  'list-weapon-range' => <<~'HTML',
    <option value="―">
    <option value="10m">
    <option value="20m">
    <option value="30m">
    <option value="至近">
    <option value="効果参照">
    HTML
  'list-weapon-type' => <<~'HTML',
    <option value="格闘">
    <option value="短剣">
    <option value="長剣">
    <option value="両手剣">
    <option value="斧">
    <option value="打撃">
    <option value="槍">
    <option value="鞭">
    <option value="弓">
    <option value="刀">
    <option value="魔導銃">
    <option value="錬金銃">
    <option value="錬金術">
    <option value="盾">
    HTML
  'list-weapon-usage' => <<~'HTML',
    <option value="片">
    <option value="片（両）">
    <option value="両">
    <option value="双">
    HTML
  'list-armour-usage' => <<~'HTML',
    <option value="胴部">
    <option value="全身">
    HTML
  'list-other-armour-usage' => <<~'HTML',
    <option value="頭部">
    <option value="胴部">
    <option value="全身">
    <option value="補助防具">
    HTML
  'list-other-item-type' => <<~'HTML',
    <option value="道具">
    <option value="呪符">
    <option value="ポーション">
    <option value="食糧">
    <option value="装飾品">
    <option value="収納">
    <option value="矢弾">
    <option value="サービス">
    HTML
  'list-reqd' => <<~'HTML',
    <option value="―">
    <option value="装備">
    <option value="使用">
    <option value="防御中1回">
    <option value="ラウンド1回">
    <option value="シーン1回">
    <option value="シーンSL回">
    <option value="シナリオ1回">
    <option value="シナリオSL回">
    <option value="隠密">
    HTML
  'list-skill-limit' => join('', map { qq|<option value="$_">\n| } 1 .. 5),
  'list-yes-no' => <<~'HTML',
    <option value="○">
    <option value="×">
    HTML
  'list-structure' => <<~'HTML',
    <option value="物理">
    <option value="魔術">
    <option value="物理／魔術">
    HTML
  'list-trap-condition' => <<~'HTML',
    <option value="トリガー型">
    <option value="エンチャント型">
    <option value="コンティニュ型">
    HTML
  'list-trap-target' => <<~'HTML',
    <option value="単体">
    <option value="範囲">
    <option value="作動者">
    <option value="接触">
    <option value="設置">
    <option value="効果参照">
    HTML
);

sub render {
  return join '', map { qq|<datalist id="$_">\n$options{$_}</datalist>\n| } @_;
}

1;
