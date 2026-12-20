################## 編集画面の入力候補 ##################
use strict;
use utf8;

package data::dx3_datalist;

require $set::data_syndrome;

# キャラクターとその他データの編集画面で候補を共用する。
my %options = (
  'list-timing' => <<~'HTML',
    <option value="オート">
    <option value="マイナー">
    <option value="メジャー">
    <option value="メジャー／リア">
    <option value="リアクション">
    <option value="セットアップ">
    <option value="イニシアチブ">
    <option value="クリンナップ">
    <option value="常時">
    <option value="効果参照">
    HTML
  'list-effect-skill' => <<~'HTML',
    <option value="―">
    <option value="シンドローム">
    <option value="〈白兵〉">
    <option value="〈射撃〉">
    <option value="〈RC〉">
    <option value="〈交渉〉">
    <option value="〈白兵〉〈射撃〉">
    <option value="〈白兵〉〈RC〉">
    <option value="〈回避〉">
    <option value="〈知覚〉">
    <option value="〈意志〉">
    <option value="〈調達〉">
    <option value="【肉体】">
    <option value="【感覚】">
    <option value="【精神】">
    <option value="【社会】">
    <option value="〈運転:〉">
    <option value="〈芸術:〉">
    <option value="〈知識:〉">
    <option value="〈情報:〉">
    <option value="効果参照">
    HTML
  'list-weapon-skill' => <<~'HTML',
    <option value="―">
    <option value="〈白兵〉">
    <option value="〈射撃〉">
    <option value="〈白兵〉〈射撃〉">
    <option value="〈交渉〉">
    <option value="〈知識:機械工学〉">
    <option value="解説参照">
    HTML
  'list-vehicle-skill' => <<~'HTML',
    <option value="〈運転:〉">
    <option value="〈運転:二輪〉">
    <option value="〈運転:四輪〉">
    <option value="〈運転:船舶〉">
    <option value="〈運転:航空機〉">
    <option value="〈運転:馬〉">
    <option value="〈運転:多脚戦車〉">
    <option value="〈運転:宇宙船〉">
    HTML
  'list-item-skill' => <<~'HTML',
    <option value="―">
    <option value="〈調達〉">
    <option value="〈知識:〉">
    <option value="〈情報:〉">
    <option value="〈情報:UGN〉">
    <option value="〈情報:FH〉">
    <option value="〈情報:ゼノス〉">
    <option value="〈情報:噂話〉">
    <option value="〈情報:裏社会〉">
    <option value="〈情報:警察〉">
    <option value="〈情報:軍事〉">
    <option value="〈情報:学問〉">
    <option value="〈情報:ウェブ〉">
    <option value="〈情報:メディア〉">
    <option value="〈情報:ビジネス〉">
    <option value="解説参照">
    HTML
  'list-weapon-type' => <<~'HTML',
    <option value="白兵">
    <option value="射撃">
    <option value="白兵／射撃">
    <option value="エンブレム／白兵">
    <option value="エンブレム／射撃">
    <option value="リレーション／白兵">
    <option value="リレーション／射撃">
    HTML
  'list-armor-type' => <<~'HTML',
    <option value="防具">
    <option value="防具※">
    <option value="防具（補助）">
    <option value="エンブレム／防具">
    <option value="エンブレム／防具（補助）">
    <option value="リレーション／防具">
    HTML
  'list-vehicle-type' => <<~'HTML',
    <option value="ヴィークル">
    <option value="エンブレム／ヴィークル">
    HTML
  'list-item-type' => <<~'HTML',
    <option value="コネ">
    <option value="一般">
    <option value="その他">
    <option value="使い捨て">
    <option value="エンブレム／コネ">
    <option value="エンブレム／一般">
    <option value="エンブレム／その他">
    <option value="エンブレム／使い捨て">
    <option value="リレーション／コネ">
    <option value="リレーション／一般">
    <option value="リレーション／その他">
    <option value="リレーション／使い捨て">
    HTML
  'list-dfclty' => <<~'HTML',
    <option value="―">
    <option value="自動成功">
    <option value="対決">
    <option value="効果参照">
    HTML
  'list-target' => <<~'HTML',
    <option value="―">
    <option value="自身">
    <option value="単体">
    <option value="3体">
    <option value="[LV+1]体">
    <option value="範囲">
    <option value="範囲（選択）">
    <option value="シーン">
    <option value="シーン（選択）">
    <option value="効果参照">
    HTML
  'list-range' => <<~'HTML',
    <option value="―">
    <option value="至近">
    <option value="武器">
    <option value="視界">
    <option value="効果参照">
    HTML
  'list-encroach' => <<~'HTML',
    <option value="―">
    <option value="1">
    <option value="2">
    <option value="3">
    <option value="4">
    <option value="5">
    <option value="6">
    <option value="7">
    <option value="8">
    <option value="10">
    <option value="20">
    <option value="1D10">
    <option value="2D10">
    <option value="4D10">
    <option value="効果参照">
    HTML
  'list-restrict' => <<~'HTML',
    <option value="―">
    <option value="ピュア">
    <option value="80%">
    <option value="100%">
    <option value="120%" class="percent120">
    <option value="120%、過負荷">
    <option value="Dロイス">
    <option value="リミット">
    <option value="RB">
    <option value="従者専用">
    HTML
);

$options{'list-impulse'} = join '', map { qq|<option value="$_->[0]">\n| } @data::impulses;
$options{'list-item-classification-note'} = join '', map { qq|<option value="$_">\n| } (
  @data::syndromes,
  qw/エフェクトアイテム 専用アイテム エンブレムアイテム トレイルアイテム リレーションアイテム/,
);
$options{'list-dlois-subcategory'} = join '', map { qq|<option value="$_">\n| } (
  (map { "${_}専用" } @data::syndromes),
  '専用',
);

sub render {
  return join '', map { qq|<datalist id="$_">\n$options{$_}</datalist>\n| } @_;
}

1;
